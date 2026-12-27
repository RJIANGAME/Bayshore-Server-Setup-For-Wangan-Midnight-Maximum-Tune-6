using System;
using System.IO;
using System.Threading;
using System.Diagnostics;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Security.Cryptography;
using System.Runtime.InteropServices;

[assembly: System.Reflection.AssemblyFileVersion("2.0.0.0")]

// Android sends a SHA-256 tag fingerprint, not the card's game credentials.
class Driver {
    public string Code, Chip;
    public static Driver FromTag(string key){
        if(!Regex.IsMatch(key,@"\A[a-f0-9]{64}\z"))throw new ArgumentException();
        using(var sha=SHA256.Create()){
            byte[] bytes=sha.ComputeHash(Encoding.ASCII.GetBytes("BayshoreTap/v1/"+key));
            decimal number=0;
            for(int i=16;i<28;i++)number=(number*256+bytes[i])%100000000000000000000m;
            return new Driver{Code=number.ToString("00000000000000000000",System.Globalization.CultureInfo.InvariantCulture),
                Chip=BitConverter.ToString(bytes,0,16).Replace("-","")};
        }
    }
}

class Reader {
    public readonly string Game, Ini;
    public Reader(string game){
        Game=game;
        Ini=Path.Combine(Path.GetDirectoryName(game),"card.ini");
    }
    // Only the original manual card is backed up. No tag catalog is read or written.
    public void Present(Driver d,Action send){
        string original=File.ReadAllText(Ini);
        if(Regex.Matches(original,@"(?im)^[ \t]*accessCode[ \t]*=[ \t]*[0-9]{20}[ \t]*\r?$").Count!=1 ||
           Regex.Matches(original,@"(?im)^[ \t]*chipId[ \t]*=[ \t]*[0-9a-f]{32}[ \t]*\r?$").Count!=1)
            throw new Exception("Check card.ini.");
        string swapped=Regex.Replace(original,@"(?im)^([ \t]*accessCode[ \t]*=[ \t]*)[0-9]{20}(?=[ \t]*\r?$)",m=>m.Groups[1].Value+d.Code);
        swapped=Regex.Replace(swapped,@"(?im)^([ \t]*chipId[ \t]*=[ \t]*)[0-9a-f]{32}(?=[ \t]*\r?$)",m=>m.Groups[1].Value+d.Chip);
        string backup=Ini+".tap-live.bak",temp=Ini+"."+Guid.NewGuid().ToString("N");
        if(File.Exists(backup))throw new Exception("Check card.ini.tap-live.bak before tapping again.");
        try{
            File.WriteAllText(temp,swapped,new UTF8Encoding(false));
            if(File.ReadAllText(Ini)!=original)throw new Exception("Card settings changed. Tap again.");
            File.Replace(temp,Ini,backup);
            try{send();}
            finally{
                if(File.ReadAllText(Ini)!=swapped)throw new Exception("Card changed externally. Original retained in card.ini.tap-live.bak.");
                for(int i=0;;i++){
                    try{File.Replace(backup,Ini,null);break;}
                    catch(IOException){if(i>=9)throw;Thread.Sleep(40);}
                }
            }
        }finally{File.Delete(temp);}
    }

}
class Keyboard {
    [DllImport("user32.dll")]static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr hwnd,out int pid);
    [DllImport("user32.dll")]static extern short GetAsyncKeyState(int key);
    [DllImport("kernel32.dll")]static extern IntPtr OpenProcess(uint access,bool inherit,int pid);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode)]static extern bool QueryFullProcessImageName(IntPtr process,uint flags,StringBuilder path,ref int size);
    [DllImport("kernel32.dll")]static extern bool CloseHandle(IntPtr h);
    public static int FocusedGame(string game){
        int pid;GetWindowThreadProcessId(GetForegroundWindow(),out pid);
        if(pid==0)return 0;
        IntPtr handle=OpenProcess(0x1000,false,pid);
        if(handle==IntPtr.Zero)return 0;
        try{
            int size=32768;var path=new StringBuilder(size);
            return QueryFullProcessImageName(handle,0,path,ref size)&&game.Equals(path.ToString(),StringComparison.OrdinalIgnoreCase)?pid:0;
        }finally{CloseHandle(handle);}
    }
    public static void Present(Reader g,Driver d,int pid){
        if(pid==0||GetAsyncKeyState(67)<0||FocusedGame(g.Game)!=pid)throw new Exception("Focus WMMT6 and tap again.");
        string prefix=@"Local\BayshoreTap.C."+pid;
        using(var sent=new EventWaitHandle(false,EventResetMode.AutoReset,prefix+".sent"))
        using(var failed=new EventWaitHandle(false,EventResetMode.AutoReset,prefix+".fail"))
        using(var request=new EventWaitHandle(false,EventResetMode.AutoReset,prefix)){
            sent.Reset();failed.Reset();request.Reset();
            g.Present(d,delegate{
                if(FocusedGame(g.Game)!=pid)throw new Exception("Keep WMMT6 focused.");
                request.Set();
                int result=WaitHandle.WaitAny(new WaitHandle[]{sent,failed},2400);
                if(result==WaitHandle.WaitTimeout){
                    if(!request.WaitOne(0))throw new Exception("Launcher did not confirm C. Check the game before retrying.");
                    throw new Exception("Launcher timeout.");
                }else if(result!=0)throw new Exception("Release keys, focus WMMT6 and tap again.");
                Thread.Sleep(200);
            });
        }
    }

}
public class Bridge {
    public volatile bool Stop;
    string response; public string Feedback { set { Interlocked.Exchange(ref response,value); } }
    public Action<string> Status,Tap;
    public static string Adb(string args,int timeout){
        string exe=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),@"Android\Sdk\platform-tools\adb.exe");
        if(!File.Exists(exe)){
            foreach(string d in Environment.GetEnvironmentVariable("PATH").Split(';')){
                if(!Path.IsPathRooted(d))continue;
                exe=Path.Combine(d,"adb.exe");if(File.Exists(exe))break;
            }
        }
        if(!File.Exists(exe))throw new Exception("Install Android SDK Platform Tools and add adb to PATH.");
        var start=new ProcessStartInfo(exe,"-d "+args){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=true};
        using(var p=Process.Start(start)){
            if(!p.WaitForExit(timeout)){p.Kill();throw new Exception("USB timeout. Check the phone prompt.");}
            string output=p.StandardOutput.ReadToEnd().Trim();
            if(p.ExitCode!=0){
                string err=p.StandardError.ReadToEnd()+output;
                if(err.Contains("USER_RESTRICTED"))throw new Exception("Allow Install via USB on the phone and try again.");
                if(args.StartsWith("install"))throw new Exception("Install failed. Check the prompt or open the APK on your phone.");
                throw new Exception("Connect one phone and approve USB debugging.");
            }
            return output;
        }
    }
    public void Run(){
        while(!Stop){
            int port=0;
            try{
                port=int.Parse(Adb("forward tcp:0 localabstract:rjiangame.bayshore.tap1",5000));
                using(var client=new TcpClient("127.0.0.1",port)){
                    client.ReceiveTimeout=2800;client.SendTimeout=2000;client.NoDelay=true;
                    Serve(client.GetStream());
                }
            }catch(Exception ex){Status(port==0?ex.Message:"Open Bayshore Tap on the phone.");}
            finally{if(port>0)try{Adb("forward --remove tcp:"+port,3000);}catch{}}
            for(int i=0;i<25&&!Stop;i++)Thread.Sleep(100);
        }
    }
    public void Serve(Stream stream){
        var input=new StreamReader(stream,Encoding.UTF8);
        var output=new StreamWriter(stream,new UTF8Encoding(false)){AutoFlush=true,NewLine="\n"};
        output.WriteLine("BAYSHORE/1");
        if(input.ReadLine()!="READY")throw new IOException();
        Feedback=null;Status("USB connected  /  Keep the phone app open");
        while(!Stop){
            string feedback=Interlocked.Exchange(ref response,null);
            if(feedback!=null){
                output.WriteLine(feedback.Replace('\r',' ').Replace('\n',' '));
                if(input.ReadLine()!="ACK")throw new IOException();
            }
            output.WriteLine("POLL");string line=input.ReadLine();
            if(line==null)throw new IOException();
            if(line!="IDLE"){
                if(!Regex.IsMatch(line,@"^TAP [a-f0-9]{64} NFC(-[ABFV])?$"))throw new IOException();
                Tap(line.Substring(4,64));
            }
            Thread.Sleep(180);
        }
    }
}
class Agent {
    public static void Run(Process game,Bridge bridge){
        var worker=new Thread(bridge.Run);
        worker.Start();
        try{game.WaitForExit();}
        finally{
            bridge.Stop=true;
            // Let an in-progress tap restore card.ini and remove its own USB forward.
            worker.Join();
        }
    }
    static int Main(string[] args){
        try{
            int id;
            if(args.Length!=2 || args[0]!="--agent" || !int.TryParse(args[1],out id))return 2;
            bool first;
            using(var mutex=new Mutex(true,@"Local\BayshoreTap1",out first))
            using(var game=Process.GetProcessById(id)){
                if(!first || !game.ProcessName.Equals("wmn6r",StringComparison.OrdinalIgnoreCase))return 3;
                var reader=new Reader(game.MainModule.FileName);
                var bridge=new Bridge();
                bridge.Status=delegate(string status){};
                bridge.Tap=delegate(string key){
                    if(bridge.Stop || game.HasExited)return;
                    if(Keyboard.FocusedGame(reader.Game)!=id){
                        bridge.Feedback="INFO Focus WMMT6 and tap again.";return;
                    }
                    try{
                        Keyboard.Present(reader,Driver.FromTag(key),id);
                        bridge.Feedback="OK Card sent to WMMT6";
                    }catch(Exception){
                        bridge.Feedback=File.Exists(reader.Ini+".tap-live.bak")?
                            "INFO Check card.ini.tap-live.bak on PC.":"INFO Check card.ini, release C and tap at the card screen.";
                    }
                };
                Run(game,bridge);
                return 0;
            }
        }catch(Exception){return 1;}
    }
}

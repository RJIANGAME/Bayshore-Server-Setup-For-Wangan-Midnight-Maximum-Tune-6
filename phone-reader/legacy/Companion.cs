using System;
using System.IO;
using System.Drawing;
using System.Windows.Forms;
using System.Threading;
using System.Diagnostics;
using System.Net.Sockets;
using System.Collections.Generic;
using System.Text;
using System.Text.RegularExpressions;
using System.Security.Cryptography;
using System.Web.Script.Serialization;
using System.Runtime.InteropServices;
using System.Xml;

public class Driver {
    public string Name, Code, Chip;
    public bool Same(Driver b){return Code==b.Code && String.Equals(Chip,b.Chip,StringComparison.OrdinalIgnoreCase);}
    public static string Hex(byte[] bytes){return BitConverter.ToString(bytes).Replace("-","");}
    public static Driver Create(string name){
        using(var rng=RandomNumberGenerator.Create()){
            byte[] id=new byte[16], digit=new byte[1];rng.GetBytes(id);
            string code="";
            while(code.Length<20){rng.GetBytes(digit);if(digit[0]<250)code+=(digit[0]%10).ToString();}
            return new Driver{Name=name,Code=code,Chip=Hex(id)};
        }
    }
}
public class Config {public string GameExecutable{get;set;} public string ProfileFile{get;set;}}
public partial class Garage {
    public string Game, Profile, Ini, Store;
    public Dictionary<string,Driver> Cards=new Dictionary<string,Driver>();
    static JavaScriptSerializer json=new JavaScriptSerializer();
    public Garage(string path,string home){
        var c=json.Deserialize<Config>(File.ReadAllText(path));
        Game=Path.GetFullPath(c.GameExecutable);
        if(!String.Equals(Path.GetFileName(Game),"wmn6r.exe",StringComparison.OrdinalIgnoreCase) ||
           Path.GetFileName(c.ProfileFile)!=c.ProfileFile || !File.Exists(Game))throw new Exception("Check your WMMT6 launch configuration.");
        Profile=Path.Combine(Path.GetDirectoryName(path),"UserProfiles",c.ProfileFile);
        Ini=Path.Combine(Path.GetDirectoryName(Game),"card.ini");
        using(var sha=SHA256.Create()) Store=Path.Combine(home,Driver.Hex(sha.ComputeHash(Encoding.UTF8.GetBytes(Profile.ToUpperInvariant())))+".dat");
        if(File.Exists(Store))Cards=json.Deserialize<Dictionary<string,Driver>>(Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(Store),null,DataProtectionScope.CurrentUser)));
        Read(null);
    }
    public void Save(){
        string temp=Store+".tmp";
        File.WriteAllBytes(temp,ProtectedData.Protect(Encoding.UTF8.GetBytes(json.Serialize(Cards)),null,DataProtectionScope.CurrentUser));
        if(File.Exists(Store))File.Replace(temp,Store,Store+".bak");else File.Move(temp,Store);
    }
    public static bool Busy(){
        foreach(string name in new[]{"wmn6r","TeknoParrotUi","AMAuthd","OpenParrotLoader64"})
            if(Process.GetProcessesByName(name).Length!=0)return true;
        return false;
    }
    public Driver Read(Driver next){
        var xml=new XmlDocument{PreserveWhitespace=true,XmlResolver=null};
        using(var r=XmlReader.Create(Profile,new XmlReaderSettings{DtdProcessing=DtdProcessing.Prohibit}))xml.Load(r);
        string root="/GameProfile/ConfigValues/FieldInformation[FieldName=";
        var codes=xml.SelectNodes(root+"'AccessCode']/FieldValue");
        var ids=xml.SelectNodes(root+"'Card ID']/FieldValue");
        if(codes.Count!=1||ids.Count!=1)throw new Exception("Check the Banapass fields in TeknoParrot.");
        var old=new Driver{Name="Original",Code=codes[0].InnerText,Chip=ids[0].InnerText};
        string ini=File.ReadAllText(Ini);
        var code=new Regex(@"(?im)^([ \t]*accessCode[ \t]*=[ \t]*)([0-9]{20})(?=[ \t]*\r?$)");
        var chip=new Regex(@"(?im)^([ \t]*chipId[ \t]*=[ \t]*)([a-f0-9]{32})(?=[ \t]*\r?$)");
        if(code.Matches(ini).Count!=1 || chip.Matches(ini).Count!=1 ||
           !old.Same(new Driver{Code=code.Match(ini).Groups[2].Value,Chip=chip.Match(ini).Groups[2].Value}))
            throw new Exception("Profile and card.ini disagree. Check client setup before switching.");
        if(next==null || old.Same(next))return old;
        if(Busy())throw new Exception("Close WMMT6, TeknoParrot and AMAuthd, then tap again.");
        if(!Regex.IsMatch(next.Code,@"^[0-9]{20}$")||!Regex.IsMatch(next.Chip,@"^[a-fA-F0-9]{32}$"))throw new Exception("Invalid driver.");
        codes[0].InnerText=next.Code; ids[0].InnerText=next.Chip;
        ini=code.Replace(ini,m=>m.Groups[1].Value+next.Code);
        ini=chip.Replace(ini,m=>m.Groups[1].Value+next.Chip);
        string suffix=".tap-"+Guid.NewGuid().ToString("N");
        try{
            xml.Save(Profile+suffix);
            File.WriteAllText(Ini+suffix,ini,new UTF8Encoding(false));
            File.Replace(Profile+suffix,Profile,Profile+".tap.bak");
            try{File.Replace(Ini+suffix,Ini,Ini+".tap.bak");}
            catch{File.Replace(Profile+".tap.bak",Profile,null);throw;}
        }finally{File.Delete(Profile+suffix);File.Delete(Ini+suffix);}
        return next;
    }
    // Temporarily present the scanned identity to the reader. Manual C keeps its normal identity.
    public void Present(Driver d,Action send){
        Validate(d);
        var current=Read(null);
        if(current.Same(d)){send();return;}
        string original=File.ReadAllText(Ini);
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

    public void Link(string hash,string name,bool fresh){
        if(Cards.ContainsKey(hash))throw new Exception("This tag is already linked.");
        if(Busy())throw new Exception("Close the game and TeknoParrot before linking.");
        var original=Read(null);
        if(!Cards.ContainsKey("default"))Cards["default"]=original;
        Cards[hash]=fresh?Driver.Create(name):new Driver{Name=name,Code=original.Code,Chip=original.Chip};
        try{Save();}catch{Cards.Remove(hash);throw;}
    }
}
class Keyboard {
    [StructLayout(LayoutKind.Explicit,Size=40)]struct Input{
        [FieldOffset(0)] public uint type;
        [FieldOffset(10)] public ushort scan;
        [FieldOffset(12)] public uint flags;
    }
    [DllImport("user32.dll")]static extern uint SendInput(uint n,Input[] inputs,int size);
    [DllImport("user32.dll")]static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr hwnd,out int pid);
    [DllImport("user32.dll")]static extern short GetAsyncKeyState(int key);
    static bool Send(uint flags){return SendInput(1,new[]{new Input{type=1,scan=0x2e,flags=flags}},40)==1;}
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
    public static void Present(Garage g,Driver d,int pid){
        if(pid==0||FocusedGame(g.Game)!=pid)throw new Exception("Focus WMMT6 and tap again.");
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
                    Hold(g.Game);
                }else if(result!=0)throw new Exception("Release keys, focus WMMT6 and tap again.");
                Thread.Sleep(200);
            });
        }
    }

    public static void Hold(string game){
        IntPtr w=GetForegroundWindow();int pid;GetWindowThreadProcessId(w,out pid);
        if(pid==0)throw new Exception("Focus the game and tap again.");
        using(var p=Process.GetProcessById(pid)){
            if(p.ProcessName.ToLowerInvariant()!="wmn6r" || !game.Equals(p.MainModule.FileName,StringComparison.OrdinalIgnoreCase))
                throw new Exception("Focus your configured game and tap again.");
        }
        foreach(int key in new[]{16,17,18,91,92,67})if(GetAsyncKeyState(key)<0)throw new Exception("Release keyboard keys first.");
        if(GetForegroundWindow()!=w||!Send(8))throw new Exception("Check game focus and Windows access level.");
        try{for(int i=0;i<24&&GetForegroundWindow()==w;i++)Thread.Sleep(50);}
        finally{if(!Send(10))throw new Exception("Press and release C manually.");}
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
class Companion : Form {
    readonly Color mint=Color.FromArgb(88,236,199),navy=Color.FromArgb(12,20,34),panel=Color.FromArgb(32,49,69);
    readonly string home=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"BayshoreTap");
    Label status,detail,pathLabel;
    TextBox name;
    Button link,fresh,restore,install;
    Garage garage;string pending;
    Bridge bridge=new Bridge();
    Thread worker;
    bool holding;
    Manager manager;
    Label active;
    void UpdateActive(){
        if(garage==null)return;
        var profile=garage.Read(null);
        active.Text="Active  /  Current profile";
        foreach(var pair in garage.Cards)if(pair.Key!="default"&&pair.Value.Same(profile)){active.Text="Active  /  "+pair.Value.Name;break;}
    }
    void Manage(){
        if(garage==null)throw new Exception("Choose WMMT6-Launch.json first.");
        using(var window=new Manager(garage,pending)){
            manager=window;
            try{window.ShowDialog(this);}
            finally{
                manager=null;
                Pending(window.Pending!=null&&!garage.Cards.ContainsKey(window.Pending)?window.Pending:null);
                restore.Enabled=garage.Cards.ContainsKey("default");UpdateActive();
                detail.Text=pending==null?"Ready for a card.":"Unlinked tag ready. Choose a driver.";
            }
        }
    }
    Label TextAt(string value,int y,int size,int height,Color color){
        var label=new Label{Text=value,Left=26,Top=y,Width=540,Height=height,ForeColor=color,Font=new Font("Segoe UI",size,FontStyle.Regular),AutoEllipsis=true};
        Controls.Add(label);return label;
    }
    Button Btn(string title,int x,int y,int width,Action action,bool primary=false){
        var b=new Button{Text=title,Left=x,Top=y,Width=width,Height=42,FlatStyle=FlatStyle.Flat,BackColor=primary?mint:panel,ForeColor=primary?navy:Color.White,Cursor=Cursors.Hand};
        b.FlatAppearance.BorderSize=0;b.Click+=delegate{Safe(action);};Controls.Add(b);return b;
    }
    void Safe(Action action){
        try{action();}catch(Exception e){Report(e is System.ComponentModel.Win32Exception?"Check Windows access level and game focus.":e.Message,false);}
    }
    void UI(Action a){if(IsHandleCreated&&!IsDisposed)try{BeginInvoke(a);}catch(InvalidOperationException){}}
    void Report(string str,bool ok){detail.Text=str;detail.ForeColor=ok?mint:Color.Khaki;bridge.Feedback=(ok?"OK ":"INFO ")+str;}
    void Pending(string key){if(manager!=null)manager.CaptureTag(key);pending=key;link.Enabled=fresh.Enabled=key!=null;}
    void LoadConfig(string path){
        var g=new Garage(path,home);
        File.WriteAllText(Path.Combine(home,"launcher.txt"),path);
        garage=g;Pending(null);pathLabel.Text=path;UpdateActive();restore.Enabled=g.Cards.ContainsKey("default");
        detail.Text="Tap a card to link it or select a driver.";
    }
    void Choose(){
        using(var d=new OpenFileDialog{Filter="WMMT6 launcher|WMMT6-Launch.json"})if(d.ShowDialog()==DialogResult.OK)LoadConfig(d.FileName);
    }
    void Link(bool create){
        if(pending==null)return;
        string label=name.Text.Trim();if(label.Length==0)throw new Exception("Enter a driver name.");
        garage.Link(pending,label,create);Pending(null);restore.Enabled=true;UpdateActive();
        Report(create?"New driver linked. Tap at the game prompt.":"Current driver linked. Tap at the game prompt.",true);
    }
    void Scan(string key){
        if(holding)return;
        int foreground=garage==null?0:Keyboard.FocusedGame(garage.Game);
        if(manager!=null&&foreground==0){
            if(!manager.Enabled || (Form.ActiveForm!=null&&Form.ActiveForm!=manager))return;
            manager.CaptureTag(key);bridge.Feedback="INFO Card received in manager";return;
        }
        if(manager==null)Pending(null);
        if(garage==null)throw new Exception("Select WMMT6-Launch.json on the PC first.");
        if(foreground==0){
            if(Process.GetProcessesByName("wmn6r").Length!=0)throw new Exception("Focus WMMT6 at the card prompt and tap again.");
            Driver known;
            if(garage.Cards.TryGetValue(key,out known))Report(known.Name+" linked. Tap at the game prompt. C unchanged.",true);
            else{Pending(key);Report("New tag. Tap in WMMT6 to register automatically, or link here.",false);}
            return;
        }
        bool created;
        Driver d=garage.ResolveGameTap(key,out created);
        if(created){
            restore.Enabled=true;
            if(manager!=null)manager.Registered(key);
            Report(d.Name+" registered. Sending card...",true);
        }
        Garage selected=garage;holding=true;
        new Thread(delegate(){
            try{Keyboard.Present(selected,d,foreground);UI(()=>Report(d.Name+(created?" registered  /  C sent":"  /  C sent"),true));}
            catch(Exception e){UI(()=>Report((created?"Driver saved. ":"")+(e is System.ComponentModel.Win32Exception?"Run the companion at the same access level as WMMT6.":e.Message),false));}
            finally{UI(()=>holding=false);}
        }).Start();
    }
    void Install(){
        string apk=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"BayshoreTap.apk");
        if(!File.Exists(apk))throw new Exception("Place BayshoreTap.apk next to this program.");
        install.Enabled=false;detail.Text="Approve the installation on your phone.";
        ThreadPool.QueueUserWorkItem(delegate{
            try{
                Bridge.Adb("install -r \""+apk+"\"",90000);
                Bridge.Adb("shell am start -n com.rjiangame.bayshore.tap/.Reader",8000);
                UI(()=>Report("Installed. Turn on NFC and tap a card.",true));
            }catch(Exception e){UI(()=>Report(e.Message,false));}
            finally{UI(()=>install.Enabled=true);}
        });
    }
    Companion(){
        Text="Bayshore Tap   /   USB reader   /   1.3.0";BackColor=navy;ForeColor=Color.White;Font=new Font("Segoe UI",10);
        AutoScaleMode=AutoScaleMode.Dpi;AutoScaleDimensions=new SizeF(96,96);
        ClientSize=new Size(592,568);FormBorderStyle=FormBorderStyle.FixedSingle;MaximizeBox=false;StartPosition=FormStartPosition.CenterScreen;
        TextAt("BAYSHORE    /    TAP",22,12,29,mint);
        status=TextAt("Connecting to phone...",60,14,59,Color.White);
        Btn("Choose launcher",26,124,174,Choose);
        install=Btn("Install phone app",210,124,174,Install);
        restore=Btn("Restore original",394,124,172,delegate{garage.Read(garage.Cards["default"]);UpdateActive();Report("Original driver selected.",true);});
        restore.Enabled=false;
        pathLabel=TextAt("Choose WMMT6-Launch.json",177,10,43,Color.LightSteelBlue);
        TextAt("DRIVER NAME",228,10,24,mint);
        name=new TextBox{Left=26,Top=257,Width=540,Font=new Font("Segoe UI",13),MaxLength=26,Text="Player 1",BackColor=panel,ForeColor=Color.White,BorderStyle=BorderStyle.FixedSingle};
        Controls.Add(name);
        link=Btn("Link current driver",26,302,265,()=>Link(false),true);
        fresh=Btn("Create new driver",301,302,265,()=>Link(true));Pending(null);
        detail=TextAt("Connect your phone and choose a launcher.",365,13,76,mint);
        TextAt("New tags register automatically when WMMT6 has focus. Press C for the active profile.",449,10,49,Color.LightSteelBlue);
        active=TextAt("Active  /  Choose launcher",512,10,49,mint);active.Width=251;
        Btn("Player && Card Manager",284,505,282,Manage,true);
        if(Array.IndexOf(Environment.GetCommandLineArgs(),"--play")>=0)WindowState=FormWindowState.Minimized;
        Shown+=delegate{
            Safe(delegate{
                Directory.CreateDirectory(home);string file=Path.Combine(home,"launcher.txt");
                string path=File.Exists(file)?File.ReadAllText(file):@"E:\WMMT6\WMMT6-Launch.json";
                if(File.Exists(path))LoadConfig(path);
            });
            bridge.Status=s=>UI(()=>{status.Text=s;if(!s.StartsWith("USB connected"))Pending(null);});
            bridge.Tap=k=>UI(()=>Safe(()=>Scan(k)));
            worker=new Thread(bridge.Run);worker.Start();
            if(garage!=null && Array.IndexOf(Environment.GetCommandLineArgs(),"--manage")>=0)UI(()=>Safe(Manage));
        };
        FormClosing+=delegate{bridge.Stop=true;};
    }
    [DllImport("user32.dll")]static extern bool SetProcessDPIAware();
    [STAThread]static void Main(){
        bool first;using(var mutex=new Mutex(true,@"Local\BayshoreTap1",out first)){
            if(!first){if(Array.IndexOf(Environment.GetCommandLineArgs(),"--play")>=0)return;MessageBox.Show("Bayshore Tap is already open.");return;}
            SetProcessDPIAware();Application.EnableVisualStyles();Application.Run(new Companion());
        }
    }
}

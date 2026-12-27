using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Threading;
class Tests {
    static void Check(bool valid){if(!valid)throw new Exception("Check failed.");}
    static void Profiles(){
        string root=Path.Combine(Path.GetTempPath(),"tap-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        try{
            var reader=new Reader(Path.Combine(root,"wmn6r.exe"));
            var tag=Driver.FromTag(new string('a',64));
            var same=Driver.FromTag(new string('a',64));
            var other=Driver.FromTag(new string('b',64));
            Check(tag.Code==same.Code && tag.Chip==same.Chip && tag.Code.Length==20 && tag.Chip.Length==32);
            Check(tag.Code!=other.Code && tag.Chip!=other.Chip);
            string manual="[card]\r\naccessCode=12345678901234567890\r\nchipId=00112233445566778899AABBCCDDEEFF\r\n";
            File.WriteAllText(reader.Ini,manual,System.Text.Encoding.UTF8);
            string original=Convert.ToBase64String(File.ReadAllBytes(reader.Ini));
            foreach(bool fail in new[]{true,false}){
                bool called=false;
                try{
                    reader.Present(tag,delegate{
                        called=true;
                        string current=File.ReadAllText(reader.Ini);
                        Check(current.Contains(tag.Code)&&current.Contains(tag.Chip));
                        if(fail)throw new TimeoutException();
                    });
                }catch(TimeoutException){Check(fail);}
                Check(called && original==Convert.ToBase64String(File.ReadAllBytes(reader.Ini)));
                Check(Directory.GetFiles(root).Length==1);
            }
            File.WriteAllText(reader.Ini,"bad");
            bool rejected=false;
            try{reader.Present(tag,delegate{throw new InvalidOperationException();});}
            catch(Exception e){rejected=e.Message=="Check card.ini.";}
            Check(rejected && File.ReadAllText(reader.Ini)=="bad");
            Console.WriteLine("PASS stable identity, manual card restoration, timeout, malformed input, no catalog");
        }finally{Directory.Delete(root,true);}
    }
    static void Protocol(){
        var listener=new TcpListener(IPAddress.Loopback,0);listener.Start();
        using(var client=new TcpClient("127.0.0.1",((IPEndPoint)listener.LocalEndpoint).Port))
        using(var server=listener.AcceptTcpClient()){
            listener.Stop();client.ReceiveTimeout=server.ReceiveTimeout=3000;
            var bridge=new Bridge();string received=null;
            bridge.Status=s=>{};bridge.Tap=s=>{received=s;bridge.Feedback="OK sent";};
            var t=new Thread(delegate(){bridge.Serve(client.GetStream());});t.Start();
            var read=new StreamReader(server.GetStream());var write=new StreamWriter(server.GetStream()){AutoFlush=true};
            Check(read.ReadLine()=="BAYSHORE/1");write.WriteLine("READY");
            Check(read.ReadLine()=="POLL");write.WriteLine("IDLE");
            Check(read.ReadLine()=="POLL");write.WriteLine("TAP "+new string('a',64)+" NFC-F");
            Check(read.ReadLine()=="OK sent");write.WriteLine("ACK");
            Check(read.ReadLine()=="POLL");bridge.Stop=true;write.WriteLine("IDLE");
            Check(t.Join(3000)&&received==new string('a',64));
            Console.WriteLine("PASS simulated tap, feedback, shutdown");
        }
    }
    static void Main(){Profiles();Protocol();}
}

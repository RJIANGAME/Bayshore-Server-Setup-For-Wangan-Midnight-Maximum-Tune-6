using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using System.Web.Script.Serialization;
class Tests {
    static void Check(bool valid){if(!valid)throw new Exception("Check failed.");}
    static void Profiles(){
        if(Garage.Busy())throw new Exception("Close WMMT6 for fixture tests.");
        string root=Path.Combine(Path.GetTempPath(),"tap-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(Path.Combine(root,"UserProfiles"));
        try{
            string game=Path.Combine(root,"wmn6r.exe"), config=Path.Combine(root,"WMMT6-Launch.json");
            File.WriteAllText(game,"");
            File.WriteAllText(config,new JavaScriptSerializer().Serialize(new Config{GameExecutable=game,ProfileFile="test.xml"}));
            File.WriteAllText(Path.Combine(root,"UserProfiles","test.xml"),
              "<GameProfile><ConfigValues><FieldInformation><FieldName>AccessCode</FieldName><FieldValue>12345678901234567890</FieldValue></FieldInformation><FieldInformation><FieldName>Card ID</FieldName><FieldValue>00112233445566778899AABBCCDDEEFF</FieldValue></FieldInformation></ConfigValues></GameProfile>");
            File.WriteAllText(Path.Combine(root,"card.ini"),"[card]\r\naccessCode=12345678901234567890\r\nchipId=00112233445566778899AABBCCDDEEFF\r\nother=keep\r\n");
            var g=new Garage(config,root);
            string autoRoot=Path.Combine(root,"auto");
            Directory.CreateDirectory(autoRoot);
            var auto=new Garage(config,autoRoot);
            string tag=new string('e',64);
            bool added;
            var manual=auto.Read(null);
            var firstTap=auto.ResolveGameTap(tag,out added);
            Check(added&&!manual.Same(firstTap)&&manual.Same(auto.Cards["default"]));
            auto.Present(firstTap,delegate{Check(File.ReadAllText(auto.Ini).Contains(firstTap.Code));});
            auto=new Garage(config,autoRoot);
            Check(firstTap.Same(auto.ResolveGameTap(tag,out added))&&!added&&auto.Cards.Count==2);
            var another=auto.ResolveGameTap(new string('f',64),out added);
            Check(added&&!another.Same(firstTap)&&another.Name!=firstTap.Name&&auto.Read(null).Same(manual));
            bool invalid=false;
            try{auto.ResolveGameTap("default",out added);}catch{invalid=true;}
            Check(invalid&&auto.Cards.Count==3);
            auto.Store=Path.Combine(autoRoot,"missing","cards.dat");
            bool blocked=false;
            try{auto.ResolveGameTap(new string('d',64),out added);}catch(DirectoryNotFoundException){blocked=true;}
            Check(blocked&&auto.Cards.Count==3&&auto.Read(null).Same(manual));
            Console.WriteLine("PASS first-tap registration, repeat, distinct accounts, manual C, invalid tag and save failure");
            string a=new string('a',64),b=new string('b',64);g.Link(a,"Player one",false);g.Link(b,"Player two",true);
            Check(g.ResolveGameTap(a,out added).Same(manual)&&!added);
            g=new Garage(config,root);
            Check(g.Cards[a].Same(g.Read(null)));Check(!g.Cards[a].Same(g.Cards[b]));
            string ini=File.ReadAllText(g.Ini),xml=File.ReadAllText(g.Profile);
            bool presented=false;
            g.Present(g.Cards[b],delegate{
                string live=File.ReadAllText(g.Ini);
                Check(live.Contains(g.Cards[b].Code)&&live.Contains(g.Cards[b].Chip)&&live.Contains("other=keep"));
                Check(File.ReadAllText(g.Profile)==xml);presented=true;
            });
            Check(presented&&ini==File.ReadAllText(g.Ini));
            try{g.Present(g.Cards[b],delegate{throw new InvalidOperationException("focus lost");});}
            catch(InvalidOperationException){}
            Check(ini==File.ReadAllText(g.Ini)&&!File.Exists(g.Ini+".tap-live.bak"));
            Console.WriteLine("PASS live card override and restore on success and failure");
            g.Read(g.Cards[b]);Check(g.Cards[b].Same(g.Read(null)));
            g.Read(g.Cards["default"]);Check(g.Cards[a].Same(g.Read(null)));
            Check(File.ReadAllText(g.Ini).Contains("other=keep"));
            var first=g.Cards[a];var second=g.Cards[b];
            string off=g.Edit(a,"New name",null,null);
            Check(!g.Cards.ContainsKey(a)&&g.Cards[off].Same(first));
            bool duplicate=false;
            try{g.Edit(off,"New name",b,null);}catch{duplicate=true;}
            Check(duplicate&&g.Cards.ContainsKey(off));
            string c=new string('c',64);
            g.Edit(off,"Updated",c,null);Check(g.Cards[c].Same(first));
            g.Edit(c,"Reassigned",c,second);
            Check(g.Cards[c].Same(second)&&g.Cards.Count==4);
            string backup=Path.Combine(root,"backup.tapbackup");
            g.Export(backup,"fixture-password");
            string newRoot=Path.Combine(root,"copies");Directory.CreateDirectory(newRoot);
            var copy=new Garage(config,newRoot);
            bool rejected=false;try{copy.Import(backup,"wrong-password");}catch{rejected=true;}
            Check(rejected&&copy.Cards.Count==0);
            Check(copy.Import(backup,"fixture-password")==3&&copy.Cards[c].Same(second));
            copy.Edit(c,"conflict",c,first);
            rejected=false;try{copy.Import(backup,"fixture-password");}catch{rejected=true;}
            Check(rejected&&copy.Cards[c].Same(first));
            var data=File.ReadAllBytes(backup);data[50]^=2;File.WriteAllBytes(backup,data);
            rejected=false;try{copy.Import(backup,"fixture-password");}catch{rejected=true;}
            Check(rejected);
            Console.WriteLine("PASS rename, unlink, duplicate, replace, reassignment, backup, wrong password, merge, conflict and tamper");
            string loose=null;
            foreach(var pair in g.Cards)if(pair.Key.StartsWith("off-"))loose=pair.Key;
            g.DeleteLocal(loose);
            g.DeleteLocal(c);
            g=new Garage(config,root);
            Check(g.Cards.Count==2&&g.Cards.ContainsKey(b)&&g.Cards["default"].Same(first));
            rejected=false;try{g.DeleteLocal("default");}catch{rejected=true;}
            Check(rejected&&g.Cards.Count==2);
            g.Read(second);
            rejected=false;try{g.DeleteLocal(b);}catch{rejected=true;}
            Check(rejected&&g.Cards.ContainsKey(b)&&g.Read(null).Same(second));
            g.Read(first);g.DeleteLocal(b);
            g=new Garage(config,root);
            Check(g.Cards.Count==1&&g.Read(null).Same(first));
            Console.WriteLine("PASS linked and unlinked deletion, persistence, original and active protection");
            File.WriteAllText(g.Ini,"bad ini");
            bool refused=false;try{g.Read(second);}catch{refused=true;}
            Check(refused&&File.ReadAllText(g.Ini)=="bad ini");
            Console.WriteLine("PASS enrollment, encrypted reload, switch, restore, mismatch refusal");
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

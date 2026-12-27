using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Windows.Forms;

public partial class Garage {
    public static bool Tag(string s){return s!=null && Regex.IsMatch(s,@"\A[a-f0-9]{64}\z");}
    public static void Validate(Driver d){
        if(d==null||String.IsNullOrWhiteSpace(d.Name)||d.Name.Length>26||d.Name.Any(char.IsControl)
            ||!Regex.IsMatch(d.Code??"",@"\A[0-9]{20}\z")||!Regex.IsMatch(d.Chip??"",@"\A[0-9a-fA-F]{32}\z"))
            throw new Exception("Enter a name, 20 access digits and 32 hexadecimal card characters.");
    }
    static void ValidateSet(Dictionary<string,Driver> data){
        if(data==null||!data.ContainsKey("default"))throw new Exception("Missing original driver.");
        foreach(var item in data){
            if(item.Key!="default"&&!Tag(item.Key)&&!Regex.IsMatch(item.Key,@"\Aoff-[a-f0-9]{32}\z"))throw new Exception("Invalid card entry.");
            Validate(item.Value);
        }
    }
    void Commit(Dictionary<string,Driver> next){
        if(Busy())throw new Exception("Close WMMT6, TeknoParrot and AMAuthd first.");
        SaveLinks(next);
    }
    void SaveLinks(Dictionary<string,Driver> next){
        ValidateSet(next);
        var old=Cards;Cards=next;
        try{Save();}catch{Cards=old;throw;}
    }
    // During play only append an unknown tag. Never change the persistent C profile.
    public Driver ResolveGameTap(string tag,out bool created){
        created=false;
        if(!Tag(tag))throw new Exception("Invalid tag. Lift the card and try again.");
        Driver existing;
        if(Cards.TryGetValue(tag,out existing))return existing;
        var current=Read(null);
        if(File.Exists(Ini+".tap-live.bak"))throw new Exception("Check card.ini.tap-live.bak before registering.");
        var next=new Dictionary<string,Driver>(Cards);
        if(!next.ContainsKey("default"))next.Add("default",current);
        int number=1;
        while(next.Values.Any(x=>String.Equals(x.Name,"Player "+number,StringComparison.OrdinalIgnoreCase)))number++;
        var driver=Driver.Create("Player "+number);
        next.Add(tag,driver);
        SaveLinks(next);
        created=true;
        return driver;
    }
    public void DeleteLocal(string key){
        if(key==null||key=="default"||!Cards.ContainsKey(key))throw new Exception("Choose a player first.");
        var next=new Dictionary<string,Driver>(Cards);
        next.Remove(key);
        if(Cards[key].Same(Read(null))&&!next.Values.Any(d=>d.Same(Cards[key])))
            throw new Exception("Select another driver with Set active or use Restore original in the main window before deleting this active player.");
        Commit(next);
    }
    public string Edit(string key,string name,string tag,Driver account){
        var copy=new Dictionary<string,Driver>(Cards);
        if(!copy.ContainsKey("default"))copy.Add("default",Read(null));
        if(key=="default")throw new Exception("Select a player.");
        if(key!=null){
            if(!copy.ContainsKey(key))throw new Exception("Select a player.");
            if(account==null)account=copy[key];
            else if(!account.Same(copy[key]))copy.Add("off-"+Guid.NewGuid().ToString("N"),copy[key]);
            copy.Remove(key);
        }
        if(account==null)throw new Exception("Missing account.");
        if(tag!=null&&(!Tag(tag)||copy.ContainsKey(tag)))throw new Exception("Tag already belongs to a player. Unlink it there first.");
        string target=tag??"off-"+Guid.NewGuid().ToString("N");
        var updated=new Driver{Name=name.Trim(),Code=account.Code,Chip=account.Chip.ToUpperInvariant()};
        copy.Add(target,updated);Commit(copy);return target;
    }
    static byte[] Magic=Encoding.ASCII.GetBytes("BSTAP110");
    static byte[] Derive(string password,byte[] salt){
        if(password.Length<12)throw new Exception("Use at least 12 characters.");
        using(var kdf=new Rfc2898DeriveBytes(password,salt,300000,HashAlgorithmName.SHA256))return kdf.GetBytes(64);
    }
    public void Export(string path,string password){
        ValidateSet(Cards);
        byte[] salt=new byte[16];using(var rng=RandomNumberGenerator.Create())rng.GetBytes(salt);
        var key=Derive(password,salt);
        using(var aes=Aes.Create())
        using(var mac=new HMACSHA256(key.Skip(32).ToArray())){
            aes.Key=key.Take(32).ToArray();aes.GenerateIV();
            byte[] plain=Encoding.UTF8.GetBytes(json.Serialize(Cards));
            using(var enc=aes.CreateEncryptor()){
                var data=Magic.Concat(salt).Concat(aes.IV).Concat(enc.TransformFinalBlock(plain,0,plain.Length)).ToArray();
                using(var file=new FileStream(path,FileMode.CreateNew,FileAccess.Write)){
                    file.Write(data,0,data.Length);file.Write(mac.ComputeHash(data),0,32);
                }
            }
        }
    }
    public int Import(string path,string password){
        if(new FileInfo(path).Length>3000000)throw new Exception("Backup too large.");
        var bytes=File.ReadAllBytes(path);
        if(bytes.Length<88||!bytes.Take(8).SequenceEqual(Magic))throw new Exception("Invalid backup.");
        var key=Derive(password,bytes.Skip(8).Take(16).ToArray());
        using(var aes=Aes.Create())
        using(var mac=new HMACSHA256(key.Skip(32).ToArray())){
            var expected=mac.ComputeHash(bytes,0,bytes.Length-32);
            int mismatch=0;
            for(int i=0;i<32;i++)mismatch|=expected[i]^bytes[bytes.Length-32+i];
            if(mismatch!=0)throw new Exception("Wrong password or damaged backup.");
            aes.Key=key.Take(32).ToArray();aes.IV=bytes.Skip(24).Take(16).ToArray();
            using(var dec=aes.CreateDecryptor()){
                var data=json.Deserialize<Dictionary<string,Driver>>(Encoding.UTF8.GetString(dec.TransformFinalBlock(bytes,40,bytes.Length-72)));
                ValidateSet(data);
                var copy=new Dictionary<string,Driver>(Cards);
                if(!copy.ContainsKey("default"))copy["default"]=Read(null);
                int count=0;
                foreach(var x in data){
                    if(x.Key=="default")continue;
                    if(copy.ContainsKey(x.Key)){
                        if(!copy[x.Key].Same(x.Value))throw new Exception("Card conflict. No drivers imported.");
                    }else{copy.Add(x.Key,x.Value);count++;}
                }
                if(count>0)Commit(copy);
                return count;
            }
        }
    }
}
public class CarInfo {
    public string Player{get;set;} public string Car{get;set;} public string Model{get;set;}
    public string Power{get;set;} public string Handling{get;set;} public string Match{get;set;}
    public static string Digest(Driver d){
        using(var hash=SHA256.Create())return Driver.Hex(hash.ComputeHash(Encoding.ASCII.GetBytes(d.Code+"|"+d.Chip.ToUpperInvariant())));
    }
    public static CarInfo[] Load(string path){
        if(new FileInfo(path).Length>8000000)throw new Exception("Catalog too large.");
        var rows=new JavaScriptSerializer{MaxJsonLength=8000000}.Deserialize<CarInfo[]>(File.ReadAllText(path));
        if(rows==null||rows.Any(x=>x==null||!Regex.IsMatch(x.Player??"",@"^\d+$")||!Regex.IsMatch(x.Match??"",@"^[A-F0-9]{64}$")))
            throw new Exception("Choose a Bayshore Tap player catalog.");
        return rows;
    }
}

class Manager:Form {
    Garage g;
    ListView list;
    Label current,scan,notice;
    TextBox name,search;
    string pending;
    Color mint=Color.FromArgb(88,236,199),panel=Color.FromArgb(32,49,69);
    string Key{get{return list.SelectedItems.Count==1?(string)list.SelectedItems[0].Tag:null;}}
    string Selected(){if(Key==null)throw new Exception("Choose a player first.");return Key;}
    public string Pending{get{return pending;}}
    public void CaptureTag(string tag){
        pending=tag;
        scan.Text=tag==null?"Waiting for a tap":g.Cards.ContainsKey(tag)?"Linked to "+g.Cards[tag].Name:"New tag   /   "+tag.Substring(0,8);
        if(tag!=null&&g.Cards.ContainsKey(tag))RefreshRows(tag);
    }
    Label Caption(Control parent,string text,int x,int y,int width,int height,Color color){
        var l=new Label{Text=text,Left=x,Top=y,Width=width,Height=height,ForeColor=color,AutoEllipsis=true,UseMnemonic=false};
        parent.Controls.Add(l);return l;
    }
    TextBox Box(Control parent,int x,int y,int w,int max,bool secret=false){
        var t=new TextBox{Left=x,Top=y,Width=w,MaxLength=max,BackColor=panel,ForeColor=Color.White,BorderStyle=BorderStyle.FixedSingle,UseSystemPasswordChar=secret};
        parent.Controls.Add(t);return t;
    }
    Button ButtonAt(Control parent,string title,int x,int y,int width,Action action,bool primary=false){
        var b=new Button{Text=title,Left=x,Top=y,Height=38,Width=width,FlatStyle=FlatStyle.Flat,BackColor=primary?mint:panel,ForeColor=primary?BackColor:Color.White};
        b.FlatAppearance.BorderSize=0;
        b.Click+=delegate{try{action();}catch(Exception e){MessageBox.Show(parent,e.Message,"Bayshore Tap");}};
        parent.Controls.Add(b);return b;
    }
    ListView Table(Control parent,int y,int h,string[] names,int[] widths){
        var v=new ListView{Left=22,Top=y,Width=734,Height=h,View=View.Details,FullRowSelect=true,MultiSelect=false,HideSelection=false,BackColor=panel,ForeColor=Color.White,BorderStyle=BorderStyle.None,HeaderStyle=ColumnHeaderStyle.Nonclickable};
        for(int i=0;i<names.Length;i++)v.Columns.Add(names[i],widths[i]);
        parent.Controls.Add(v);return v;
    }
    void RefreshRows(string target){
        var active=g.Read(null);
        var found=g.Cards.FirstOrDefault(x=>x.Key!="default"&&x.Value.Same(active));
        current.Text="ACTIVE    /    "+(found.Value==null?"Current profile":found.Value.Name);
        list.Items.Clear();name.Clear();
        foreach(var item in g.Cards.Where(x=>x.Key!="default").OrderBy(x=>x.Value.Name)){
            string id=Garage.Tag(item.Key)?item.Key.Substring(0,8):"Unlinked";
            var row=new ListViewItem(new[]{item.Value.Name,id,"•••• "+item.Value.Code.Substring(16),item.Value.Same(active)?"Active":"Ready"}){Tag=item.Key};
            if(!row.SubItems.Cast<ListViewItem.ListViewSubItem>().Any(s=>s.Text.IndexOf(search.Text.Trim(),StringComparison.OrdinalIgnoreCase)>=0))continue;
            if(item.Value.Same(active))row.ForeColor=mint;
            list.Items.Add(row);if(item.Key==target){row.Selected=true;row.EnsureVisible();}
        }
    }
    bool Confirm(string message){return MessageBox.Show(this,message,"Bayshore Tap",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)==DialogResult.Yes;}
    public void Registered(string key){
        Done(key,"New tag registered. Your C profile is unchanged.");
    }
    void Done(string key,string message){CaptureTag(null);search.Clear();RefreshRows(key);notice.Text=message;}
    void DeletePlayer(){
        string key=Selected();
        var driver=g.Cards[key];
        string tag=Garage.Tag(key)?"Tag "+key.Substring(0,8)+" will be unlinked.":"No tag is linked.";
        if(!Confirm("Delete "+driver.Name+" from this PC?\n\n"+tag+"\nServer saves, other drivers and the original card backup will stay intact.\n\nExport a backup first if you want to restore this entry later."))return;
        g.DeleteLocal(key);
        Done(null,"Player removed from this PC. Server saves preserved.");
    }
    void ReplaceTag(bool remove){
        string key=Selected(),newTag=remove?null:pending;
        if(remove&&!Garage.Tag(key))throw new Exception("Already unlinked.");
        if(!remove&&(newTag==null||g.Cards.ContainsKey(newTag)))throw new Exception("Tap an unlinked replacement card first.");
        string driver=g.Cards[key].Name;
        if(!Confirm((remove?"Unlink card from ":"Assign scanned card to ")+driver+"? Any old tag will stop working. The save stays intact."))return;
        Done(g.Edit(key,driver,newTag,null),remove?"Tag removed. Driver retained.":"Tag linked to "+driver+".");
    }
    Form Dialog(string title,int h){
        return new Form{Text=title,Font=Font,BackColor=BackColor,ForeColor=Color.White,AutoScaleMode=AutoScaleMode.Dpi,AutoScaleDimensions=new SizeF(96,96),ClientSize=new Size(778,h),FormBorderStyle=FormBorderStyle.FixedDialog,StartPosition=FormStartPosition.CenterParent,MaximizeBox=false,MinimizeBox=false};
    }
    void Account(){
        string key=Key,tag=pending;
        if(tag!=null&&g.Cards.ContainsKey(tag))tag=null;
        using(var f=Dialog("Existing Bayshore account",480)){
            Caption(f,"SERVER PLAYERS    /    Optional read-only catalog",22,18,720,24,mint);
            var filter=Box(f,22,52,423,80);
            var view=Table(f,94,158,new[]{"Player ID","Car name","Model","Power","Handling"},new[]{115,230,125,115,120});
            CarInfo[] rows=new CarInfo[0];
            Action show=delegate{
                view.Items.Clear();
                foreach(var row in rows.Where(r=>(r.Player+" "+r.Car+" "+r.Model).IndexOf(filter.Text.Trim(),StringComparison.OrdinalIgnoreCase)>=0).Take(300))
                    view.Items.Add(new ListViewItem(new[]{row.Player,row.Car??"—",row.Model??"—",row.Power??"—",row.Handling??"—"}){Tag=row});
            };
            filter.TextChanged+=delegate{show();};
            ButtonAt(f,"Open server catalog",462,44,294,delegate{
                using(var open=new OpenFileDialog{Filter="Bayshore players|*.taplist"}){
                    if(open.ShowDialog(f)!=DialogResult.OK)return;
                    rows=CarInfo.Load(open.FileName);show();
                    f.Text="Search player ID, car or model   /   "+rows.Length+" rows   /   First 300 matches";
                }
            });
            Caption(f,"Use your own account details. Select a car above to verify the account before saving.",22,265,734,42,Color.LightSteelBlue);
            Caption(f,"Driver name",22,310,190,25,mint);Caption(f,"Access code",225,310,185,25,mint);Caption(f,"Card ID",432,310,270,25,mint);
            var nick=Box(f,22,338,190,26);var code=Box(f,225,338,194,64,true);var chip=Box(f,432,338,324,64,true);
            nick.Text=key==null?"":g.Cards[key].Name;
            Caption(f,tag==null?"New driver will be unlinked until you assign a tag.":"New driver will use tag "+tag.Substring(0,8)+".",22,376,734,25,Color.LightSteelBlue);
            Action<bool> save=replace=>{
                var account=new Driver{Name=nick.Text.Trim(),Code=code.Text.Trim(),Chip=chip.Text.Trim()};
                Garage.Validate(account);
                if(view.SelectedItems.Count>0&&((CarInfo)view.SelectedItems[0].Tag).Match!=CarInfo.Digest(account))throw new Exception("Details do not match that player.");
                if(replace&&!Confirm("Reassign "+g.Cards[key].Name+" to this account? The old driver will be kept unlinked."))return;
                var result=g.Edit(replace?key:null,account.Name,replace?(Garage.Tag(key)?key:null):tag,account);
                Done(result,"Account added. Select Set active before launching.");f.Close();
            };
            ButtonAt(f,"Reassign selected driver",22,416,342,()=>save(true)).Enabled=key!=null;
            ButtonAt(f,"Add existing account",380,416,376,()=>save(false),true);
            f.ShowDialog(this);
        }
    }
    void Backup(bool export){
        using(FileDialog file=export?(FileDialog)new SaveFileDialog{FileName="Drivers-"+DateTime.Now.ToString("yyyyMMdd-HHmmss"),OverwritePrompt=true}:new OpenFileDialog()){
            file.Filter="Encrypted driver backup|*.tapbackup";file.DefaultExt="tapbackup";
            if(file.ShowDialog(this)!=DialogResult.OK)return;
            using(var f=Dialog("Encrypted driver backup",214)){
                Caption(f,export?"Use a password of at least 12 characters. Keep it safe for restores.":"Enter the backup password. Existing links will be kept.",22,22,730,42,mint);
                var password=Box(f,22,76,350,256,true);var confirm=Box(f,394,76,362,256,true);
                confirm.Visible=export;
                if(export)Caption(f,"Repeat password",394,109,360,26,Color.White);
                ButtonAt(f,export?"Save encrypted backup":"Merge drivers",22,150,734,delegate{
                    if(export){
                        if(password.Text!=confirm.Text)throw new Exception("Passwords differ.");
                        g.Export(file.FileName,password.Text);notice.Text="Encrypted backup saved.";
                    }else{int added=g.Import(file.FileName,password.Text);Done(null,added+" drivers imported.");}
                    f.Close();
                },true);
                f.ShowDialog(this);
            }
        }
    }
    public Manager(Garage garage,string tag){
        g=garage;Text="Bayshore Tap    /    Player & Card Manager";BackColor=Color.FromArgb(12,20,34);ForeColor=Color.White;Font=new Font("Segoe UI",10);
        AutoScaleMode=AutoScaleMode.Dpi;AutoScaleDimensions=new SizeF(96,96);
        ClientSize=new Size(778,559);FormBorderStyle=FormBorderStyle.FixedDialog;MaximizeBox=false;StartPosition=FormStartPosition.CenterParent;
        current=Caption(this,"",22,21,396,30,mint);scan=Caption(this,"",423,21,333,30,Color.Khaki);
        Caption(this,"Find player or tag",22,63,155,28,Color.LightSteelBlue);search=Box(this,182,60,322,64);
        ButtonAt(this,"Existing account",518,53,238,Account);
        list=Table(this,108,194,new[]{"Driver","NFC tag","Access ending","Profile"},new[]{270,155,160,125});
        Caption(this,"Driver name",22,326,128,27,mint);name=Box(this,158,323,310,26);
        list.SelectedIndexChanged+=delegate{if(Key!=null)name.Text=g.Cards[Key].Name;};
        search.TextChanged+=delegate{RefreshRows(null);};
        ButtonAt(this,"Rename",481,316,132,delegate{var k=Selected();Done(g.Edit(k,name.Text,Garage.Tag(k)?k:null,null),"Local driver renamed.");});
        ButtonAt(this,"Set active",625,316,131,delegate{string k=Selected();g.Read(g.Cards[k]);Done(k,"Active profile updated.");},true);
        ButtonAt(this,"Assign / replace tag",22,373,207,()=>ReplaceTag(false));
        ButtonAt(this,"Unlink tag",240,373,146,()=>ReplaceTag(true));
        ButtonAt(this,"Export backup",397,373,172,()=>Backup(true));
        ButtonAt(this,"Import backup",580,373,176,()=>Backup(false));
        Caption(this,"Tap a new card here, select a player and choose Assign / replace tag. When WMMT6 has focus, taps go to the game instead.",22,433,734,55,Color.LightSteelBlue);
        notice=Caption(this,"Local names and card links do not change server saves.",22,494,537,55,mint);
        var delete=ButtonAt(this,"Delete player",570,489,186,DeletePlayer);
        delete.BackColor=Color.FromArgb(136,42,55);
        delete.Enabled=false;
        list.SelectedIndexChanged+=delegate{delete.Enabled=Key!=null;};
        Shown+=delegate{RefreshRows(null);CaptureTag(tag);};
    }
}

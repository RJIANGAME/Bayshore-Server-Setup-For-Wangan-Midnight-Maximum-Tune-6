package com.rjiangame.bayshore.tap;

import android.app.Activity;
import android.os.*;
import android.content.Intent;
import android.provider.Settings;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.view.*;
import android.widget.*;
import android.nfc.*;
import android.net.LocalServerSocket;
import android.net.LocalSocket;
import java.io.*;
import java.security.MessageDigest;
import java.util.concurrent.atomic.AtomicReference;
import java.util.Locale;

public final class Reader extends Activity implements NfcAdapter.ReaderCallback {
    static final int BG=0xff091524, PANEL=0xff13263b, MINT=0xff56f6c2, SOFT=0xffacc4db, WHITE=0xfff1f7ff, GOLD=0xffffcc75;
    volatile boolean alive=true, active, connected;
    volatile LocalSocket usb;
    volatile LocalServerSocket server;
    final AtomicReference<String> tap=new AtomicReference<>();
    NfcAdapter nfc;
    TextView state, hint, link, scan;
    Button control;
    CardView image;
    String last="";
    long lastAt;
    boolean paused;
    int dp(int x){return Math.round(x*getResources().getDisplayMetrics().density);}
    GradientDrawable box(int color,int r){
        GradientDrawable g=new GradientDrawable(); g.setColor(color); g.setCornerRadius(dp(r)); return g;
    }
    TextView label(LinearLayout panel,String text,int size,int color,boolean bold,int margin){
        TextView t=new TextView(this);
        t.setText(text);t.setTextSize(size);t.setTextColor(color);
        t.setTypeface(Typeface.create("sans-serif",bold?Typeface.BOLD:Typeface.NORMAL));
        t.setGravity(Gravity.CENTER); t.setPadding(0,dp(margin),0,0);
        panel.addView(t,new LinearLayout.LayoutParams(-1,-2)); return t;
    }
    class CardView extends View {
        final Paint p=new Paint(1);
        CardView(){super(Reader.this);}
        protected void onDraw(Canvas c){
            float a=Math.min(getHeight()/204f,getWidth()/300f);
            c.translate(getWidth()/2f,getHeight()/2f); c.scale(a,a);
            int ink=connected&&active?MINT:SOFT;
            p.setStyle(Paint.Style.STROKE); p.setStrokeWidth(1.4f);
            for(int r=68;r<=100;r+=16){p.setColor(ink);p.setAlpha(105-(r-68)*2);c.drawCircle(0,0,r,p);}
            c.rotate(-13);p.setStyle(Paint.Style.FILL); p.setColor(ink);
            c.drawRoundRect(-67,-42,67,42,10,10,p);
            p.setColor(BG);p.setTextSize(13);p.setFakeBoldText(true);c.drawText("BAYSHORE",-55,-18,p);
            p.setStrokeCap(Paint.Cap.ROUND);p.setStrokeWidth(4);
            c.drawLine(-53,14,-12,14,p);c.drawLine(-53,24,-26,24,p);
            p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(3.5f);
            for(int r=12;r<=32;r+=10)c.drawArc(17-r,-r,17+r,r,-43,86,false,p);
        }
    }
    public void onCreate(Bundle b){
        super.onCreate(b);
        nfc=NfcAdapter.getDefaultAdapter(this);
        ScrollView scroll=new ScrollView(this);scroll.setFillViewport(true);scroll.setBackgroundColor(BG);
        scroll.setOnApplyWindowInsetsListener((v,w)->{
            v.setPadding(w.getSystemWindowInsetLeft(),w.getSystemWindowInsetTop(),w.getSystemWindowInsetRight(),w.getSystemWindowInsetBottom());return w;
        });
        LinearLayout content=new LinearLayout(this);content.setOrientation(LinearLayout.VERTICAL);
        content.setGravity(Gravity.CENTER);content.setPadding(dp(22),dp(18),dp(22),dp(22));scroll.addView(content);
        TextView logo=label(content,"BAYSHORE    /    TAP",16,MINT,true,0);logo.setLetterSpacing(.13f);
        link=label(content,"",14,SOFT,false,14);
        image=new CardView();content.addView(image,new LinearLayout.LayoutParams(-1,dp(224)));
        state=label(content,"",30,WHITE,true,8); state.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        hint=label(content,"",16,SOFT,false,10);hint.setMinHeight(dp(84));
        scan=label(content,"No card scanned",15,WHITE,true,0);
        scan.setBackground(box(PANEL,16));scan.setPadding(dp(14),dp(18),dp(14),dp(18));
        control=new Button(this);control.setAllCaps(false);control.setTextColor(BG);control.setTextSize(17);
        control.setBackground(box(MINT,14));LinearLayout.LayoutParams params=new LinearLayout.LayoutParams(-1,dp(56));
        params.topMargin=dp(18);content.addView(control,params);
        control.setOnClickListener(v->{
            if(nfc!=null&&!nfc.isEnabled()){startActivity(new Intent(Settings.ACTION_NFC_SETTINGS));return;}
            paused=!paused; updateReader();
        });
        label(content,"USB only   ·   Banapassport + NFC tags",13,SOFT,false,20);
        setContentView(scroll); new Thread(this::serve,"USB reader").start();
    }
    public void onResume(){super.onResume();updateReader();}
    public void onPause(){
        active=false;tap.set(null);if(nfc!=null)nfc.disableReaderMode(this);
        super.onPause();
    }
    public void onDestroy(){
        alive=false;
        try{if(usb!=null)usb.close();}catch(Exception ignored){}
        try{if(server!=null)server.close();}catch(Exception ignored){}
        super.onDestroy();
    }
    void updateReader(){
        active=!paused && nfc!=null && nfc.isEnabled();
        if(active){
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            nfc.enableReaderMode(this,this,NfcAdapter.FLAG_READER_NFC_A|NfcAdapter.FLAG_READER_NFC_B|
                NfcAdapter.FLAG_READER_NFC_F|NfcAdapter.FLAG_READER_NFC_V|NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK,null);
        }else{
            getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            tap.set(null); if(nfc!=null)nfc.disableReaderMode(this);
        }
        display();
    }
    void display(){
        link.setText(connected?"●  USB connected":"○  Waiting for Windows");
        link.setTextColor(connected?MINT:GOLD);image.invalidate();
        boolean off=nfc==null||!nfc.isEnabled();
        state.setText(off?"NFC is off":paused?"Reader paused":connected?"Tap your card":"Connect by USB");
        hint.setText(nfc==null?"This device has no NFC reader.":off?"Turn on NFC in phone settings.":paused?"Resume to accept cards.":connected?
            "Hold one card against the back of your phone. Lift it before tapping again.":
            "Start Bayshore Tap on the PC and allow USB debugging. You can test a card offline.");
        control.setEnabled(nfc!=null);control.setText(off?"Open NFC settings":paused?"Resume reader":"Pause reader");
    }
    void result(String text,boolean ok){
        runOnUiThread(()->{
            if(!active)return;
            scan.setTextColor(ok?MINT:GOLD);scan.setText(text);
            Vibrator v=getSystemService(Vibrator.class);
            if(v!=null)v.vibrate(VibrationEffect.createOneShot(ok?55:110,VibrationEffect.DEFAULT_AMPLITUDE));
        });
    }
    public synchronized void onTagDiscovered(Tag tag){
        if(!active)return;
        byte[] id=tag.getId();
        if(id==null||id.length==0){result("No readable card ID",false);return;}
        try{
            String type="NFC";
            for(String t:tag.getTechList()){
                if(t.matches(".*Nfc[ABFV]"))type="NFC-"+t.charAt(t.length()-1);
            }
            StringBuilder h=new StringBuilder();
            for(byte b:MessageDigest.getInstance("SHA-256").digest(id))h.append(String.format(Locale.ROOT,"%02x",b&255));
            String key=h.toString();
            long now=SystemClock.elapsedRealtime();
            if(last.equals(key)&&now-lastAt<2500)return;
            last=key;lastAt=now;
            if(!connected){result(type+"  ·  "+key.substring(0,8)+"  ·  Read offline",true);return;}
            if(tap.compareAndSet(null,"TAP "+key+" "+type))result(type+"  ·  "+key.substring(0,8)+"  ·  Card read",true);
        }catch(Exception e){result("Could not read card",false);}
    }
    void serve(){
        while(alive){
            try(LocalServerSocket listener=new LocalServerSocket("rjiangame.bayshore.tap1")){
                server=listener;
                while(alive){
                    try(LocalSocket s=listener.accept()){
                        int uid=s.getPeerCredentials().getUid();
                        if(uid!=2000&&uid!=0&&uid!=1000)continue;
                        usb=s;s.setSoTimeout(6000);
                        BufferedReader input=new BufferedReader(new InputStreamReader(s.getInputStream(),"UTF-8"));
                        PrintWriter output=new PrintWriter(new OutputStreamWriter(s.getOutputStream(),"UTF-8"),true);
                        if(!"BAYSHORE/1".equals(input.readLine()))continue;
                        tap.set(null);connected=true;runOnUiThread(this::display);output.println("READY");
                        while(alive){
                            String cmd=input.readLine();if(cmd==null)break;
                            if("POLL".equals(cmd)){
                                String value=tap.getAndSet(null);output.println(active&&value!=null?value:"IDLE");
                            }else if(cmd.startsWith("OK ")||cmd.startsWith("INFO ")){
                                result(cmd.substring(cmd.indexOf(' ')+1),cmd.startsWith("OK "));output.println("ACK");
                            }else break;
                        }
                    }catch(IOException ignored){}finally{
                        connected=false;usb=null;tap.set(null);if(alive)runOnUiThread(this::display);
                    }
                }
            }catch(IOException e){SystemClock.sleep(800);}
        }
    }
}

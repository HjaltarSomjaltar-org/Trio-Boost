import Toybox.Lang;
using Toybox.Application;
using Toybox.Cryptography as Crypto;
using Toybox.Graphics;
using Toybox.System;
using Toybox.WatchUi;

// Generic offline cryptographic capability probe. No device I/O.
class LabApp extends Application.AppBase {
    var bench;
    function initialize(){AppBase.initialize();}
    function onStop(state as Lang.Dictionary or Null) as Void{if(bench!=null){bench.shutdown();}}
    function getInitialView(){
        bench = new BenchView();
        return [bench, new BenchInput(bench)];
    }
}
class LabView extends WatchUi.View {
    var keyStatus="Not run"; var sharedStatus="Not run"; var result="Ready";
    var keyMs=0; var totalMs=0;
    var shaStatus="Not run"; var hmacStatus="Not run"; var bufferStatus="Not run";
    var minFree=0; var totalMemory=0;
    function sameBytes(a,b){
        if(a==null || b==null || a.size()!=b.size()){return false;}
        for(var i=0;i<a.size();i++){if(a[i]!=b[i]){return false;}}
        return true;
    }
    function sampleMemory(){
        var stats=System.getSystemStats();
        if(stats.freeMemory<minFree){minFree=stats.freeMemory;}
    }
    function testSha(){
        // Public SHA-256 test vector: ASCII abc.
        var hash=new Crypto.Hash({:algorithm=>Crypto.HASH_SHA256});
        hash.update([0x61]b); hash.update([0x62,0x63]b);
        var expected=[0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23,0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad]b;
        return sameBytes(hash.digest(),expected);
    }
    function testHmac(){
        // RFC 4231 case 1; public fixture, never a device credential.
        var key=[0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b,0x0b]b;
        var mac=new Crypto.HashBasedMessageAuthenticationCode({:algorithm=>Crypto.HASH_SHA256,:key=>key});
        mac.update([0x48,0x69,0x20,0x54]b); mac.update([0x68,0x65,0x72,0x65]b);
        var expected=[0xb0,0x34,0x4c,0x61,0xd8,0xdb,0x38,0x53,0x5c,0xa8,0xaf,0xce,0xaf,0x0b,0xf1,0x2b,0x88,0x1d,0xc2,0x00,0xc9,0x83,0x3d,0xa7,0x26,0xe9,0x37,0x6c,0x2e,0x32,0xcf,0xf7]b;
        return sameBytes(mac.digest(),expected);
    }
    function testBuffer(){
        // Arbitrary local fixture; no radio, device framing, or medical data.
        var input=[0]b;
        for(var i=1;i<257;i++){input=input.add((i*37)%256);}
        var output=[0]b; var count=0;
        for(var offset=0;offset<input.size();offset+=20){
            var end=offset+20;
            if(end>input.size()){end=input.size();}
            var chunk=input.slice(offset,end);
            if(chunk.size()!=end-offset){return false;}
            if(count==0){output=chunk;}else{output=output.addAll(chunk);}
            count++; sampleMemory();
        }
        return count==13 && sameBytes(input,output);
    }
    function initialize(){View.initialize();}
    function duration(start){
        var delta=System.getTimer().toLong()-start.toLong();
        if(delta<0){delta+=4294967296l;}
        return delta;
    }
    function runTest(){
        var started=System.getTimer();
        keyStatus="Pending";sharedStatus="Not run";result="Testing";
        keyMs=0;totalMs=0;
        shaStatus="Not run";hmacStatus="Not run";bufferStatus="Not run";
        var stats=System.getSystemStats();
        minFree=stats.freeMemory;totalMemory=stats.totalMemory;
        try{
            var alice=new Crypto.KeyPair({:algorithm=>Crypto.KEY_PAIR_ELLIPTIC_CURVE_SECP256R1});
            var bob=new Crypto.KeyPair({:algorithm=>Crypto.KEY_PAIR_ELLIPTIC_CURVE_SECP256R1});
            keyMs=duration(started); sampleMemory();
            keyStatus="PASS";
            sharedStatus="Pending";
            var one=new Crypto.KeyAgreement({:protocol=>Crypto.KEY_AGREEMENT_ECDH,:privateKey=>alice.getPrivateKey()});
            var two=new Crypto.KeyAgreement({:protocol=>Crypto.KEY_AGREEMENT_ECDH,:privateKey=>bob.getPrivateKey()});
            one.addKey(bob.getPublicKey());two.addKey(alice.getPublicKey());
            var a=one.generateSecret();var b=two.generateSecret();
            var equal=a!=null && b!=null && a.size()==32 && b.size()==32;
            var nonzero=false;
            if(equal){
                for(var i=0;i<a.size();i++){if(a[i]!=b[i]){equal=false;}if(a[i]!=0){nonzero=true;}}
            }
            sharedStatus=equal && nonzero?"PASS":"FAIL";
            sampleMemory();
        }catch(e){
            if(keyStatus=="Pending"){keyStatus="ERROR";}else{sharedStatus="ERROR";}
            result="Crypto API error";
        }
        try{shaStatus=testSha()?"PASS":"FAIL";}catch(e){shaStatus="ERROR";}
        sampleMemory();
        try{hmacStatus=testHmac()?"PASS":"FAIL";}catch(e){hmacStatus="ERROR";}
        sampleMemory();
        try{bufferStatus=testBuffer()?"PASS":"FAIL";}catch(e){bufferStatus="ERROR";}
        sampleMemory();
        var passed=(keyStatus.equals("PASS") && sharedStatus.equals("PASS") && shaStatus.equals("PASS") && hmacStatus.equals("PASS") && bufferStatus.equals("PASS"));
        result=passed?"All offline PASS":"Check results";
        totalMs=duration(started);
        WatchUi.requestUpdate();
    }
    function line(dc,y,s,font,color){
        dc.setColor(color,Graphics.COLOR_TRANSPARENT);
        dc.drawText(130,y,font,s,Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
    function onUpdate(dc as Graphics.Dc) as Void{
        dc.setColor(0xffddaa,Graphics.COLOR_BLACK);dc.clear();
        dc.setColor(0xffaa55,Graphics.COLOR_TRANSPARENT);dc.drawCircle(130,130,123);
        line(dc,29,"BGTP G7 LAB",Graphics.FONT_TINY,0xffaa55);
        line(dc,48,"v0.2.5 | OFFLINE",Graphics.FONT_XTINY,0xffddaa);
        line(dc,73,"P256 "+keyStatus+" | ECDH "+sharedStatus,Graphics.FONT_XTINY,0xffddaa);
        line(dc,94,"SHA256: "+shaStatus,Graphics.FONT_TINY,0xffddaa);
        line(dc,115,"HMAC: "+hmacStatus,Graphics.FONT_TINY,0xffddaa);
        line(dc,136,"Buffer: "+bufferStatus,Graphics.FONT_TINY,0xffddaa);
        line(dc,156,"Free min: "+(minFree/1024).format("%d")+"/"+(totalMemory/1024).format("%d")+" kB",Graphics.FONT_XTINY,0xffddaa);
        line(dc,176,"Total: "+totalMs.format("%d")+" ms",Graphics.FONT_XTINY,0xffddaa);
        line(dc,195,result,Graphics.FONT_XTINY,result.equals("All offline PASS")?0x00ffaa:0xffddaa);
        line(dc,214,"START: run test",Graphics.FONT_XTINY,0xffaa55);
        line(dc,231,"No radio",Graphics.FONT_XTINY,0xaaaaaa);
    }
}
class LabInput extends WatchUi.BehaviorDelegate{
    var view;
    function initialize(v){BehaviorDelegate.initialize();view=v;}
    function onSelect() as Boolean{view.runTest();return true;}
}

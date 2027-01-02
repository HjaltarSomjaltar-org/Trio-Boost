import Toybox.Lang;
using Toybox.Application;
using Toybox.Cryptography as Crypto;
using Toybox.Graphics;
using Toybox.System;
using Toybox.WatchUi;

// Generic offline cryptographic capability probe. No device I/O.
class LabApp extends Application.AppBase {
    function initialize(){AppBase.initialize();}
    function getInitialView(){
        var view = new LabView();
        return [view, new LabInput(view)];
    }
}
class LabView extends WatchUi.View {
    var keyStatus="Not run"; var sharedStatus="Not run"; var result="Ready";
    var keyMs=0; var totalMs=0;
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
        try{
            var alice=new Crypto.KeyPair({:algorithm=>Crypto.KEY_PAIR_ELLIPTIC_CURVE_SECP256R1});
            var bob=new Crypto.KeyPair({:algorithm=>Crypto.KEY_PAIR_ELLIPTIC_CURVE_SECP256R1});
            keyMs=duration(started);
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
            result=equal && nonzero?"Offline test passed":"Mismatch / size";
        }catch(e){
            if(keyStatus=="Pending"){keyStatus="ERROR";}else{sharedStatus="ERROR";}
            result="Crypto API error";
        }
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
        line(dc,35,"BGTP G7 LAB",Graphics.FONT_TINY,0xffaa55);
        line(dc,54,"v0.2.0 | OFFLINE",Graphics.FONT_XTINY,0xffddaa);
        line(dc,82,"P-256 keys: "+keyStatus,Graphics.FONT_TINY,0xffddaa);
        line(dc,104,"ECDH agreement: "+sharedStatus,Graphics.FONT_XTINY,0xffddaa);
        line(dc,130,"Keys: "+keyMs.format("%d")+" ms",Graphics.FONT_XTINY,0xffddaa);
        line(dc,150,"Total: "+totalMs.format("%d")+" ms",Graphics.FONT_XTINY,0xffddaa);
        line(dc,174,result,Graphics.FONT_XTINY,result=="Offline test passed"?0x00ffaa:0xffddaa);
        line(dc,194,"START: run test",Graphics.FONT_TINY,0xffaa55);
        line(dc,218,"No sensor connection",Graphics.FONT_XTINY,0xaaaaaa);
    }
}
class LabInput extends WatchUi.BehaviorDelegate{
    var view;
    function initialize(v){BehaviorDelegate.initialize();view=v;}
    function onSelect() as Boolean{view.runTest();return true;}
}

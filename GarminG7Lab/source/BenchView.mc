import Toybox.Lang;
using Toybox.BluetoothLowEnergy as Ble;
using Toybox.Graphics;
using Toybox.System;
using Toybox.Timer;
using Toybox.WatchUi;

// Single synthetic fixture only; no medical profiles or writes.
class BenchView extends WatchUi.View {
    var serviceId; var valueId; var timer; var delegate; var target; var candidate;
    var state=0; var registered=false; var label="Ready"; var started=0; var pairedAt=0; var readAt=0;
    var scanMs=0; var connectMs=0; var readMs=0; var samples=0; var rssi=0; var statusCode=0;
    function initialize(){
        View.initialize();
        serviceId=Ble.stringToUuid("d14af680-8435-46ce-a2d9-530cbd330001");
        valueId=Ble.stringToUuid("d14af680-8435-46ce-a2d9-530cbd330002");
        timer=new Timer.Timer(); delegate=new BenchEvents(self);
    }
    function elapsed(t){var d=System.getTimer().toLong()-t.toLong();if(d<0){d+=4294967296l;}return d;}
    function start(){
        if(state!=0){finish("Stopped");return;}
        if(target!=null){label="Cleanup failed";WatchUi.requestUpdate();return;}
        started=System.getTimer();scanMs=0;connectMs=0;readMs=0;samples=0;rssi=0;statusCode=0;candidate=null;
        state=1;label="Registering";
        try{
            Ble.setDelegate(delegate);
            timer.start(method(:tick),250,true);
            if(registered){scan();}else{Ble.registerProfile({:uuid=>serviceId,:characteristics=>[{:uuid=>valueId,:descriptors=>[]}]});}
        }catch(e){finish("Start error");}
        WatchUi.requestUpdate();
    }
    function scan(){state=2;label="Scanning fixture";Ble.setScanState(Ble.SCAN_STATE_SCANNING);}
    function profile(uuid,status){
        if(!uuid.equals(serviceId)){return;}
        if(status==Ble.STATUS_SUCCESS){registered=true;}
        if(state!=1){return;}
        statusCode=status;
        if(!registered){finish("Profile error");return;}
        try{scan();}catch(e){finish("Scan error");}
    }
    function scans(results){
        if(state!=2){return;}
        try{
            var item=results.next();
            while(item!=null){
                var ids=item.getServiceUuids(); var id=ids==null?null:ids.next();
                while(id!=null){
                    if(id.equals(serviceId)){
                        candidate=item;rssi=item.getRssi();scanMs=elapsed(started);
                        state=3;label="Fixture found";Ble.setScanState(Ble.SCAN_STATE_OFF);return;
                    }
                    id=ids.next();
                }
                item=results.next();
            }
        }catch(e){finish("Scan result error");}
    }
    function scanChanged(mode,status){
        if(state!=2 && state!=3){return;}
        statusCode=status;
        if(status!=Ble.STATUS_SUCCESS){finish("Scan state error");return;}
        if(state==3 && mode==Ble.SCAN_STATE_OFF && candidate!=null){
            try{
                state=4;label="Connecting";pairedAt=System.getTimer();
                target=Ble.pairDevice(candidate);candidate=null;
                if(target==null){finish("Pair error");}
            }catch(e){finish("Pair error");}
        }
    }
    function tick(){
        if(state==0){return;}
        if(elapsed(started)>45000){finish("Timeout");return;}
        try{
            if(state==4 && target!=null && target.isConnected()){
                connectMs=elapsed(pairedAt);
                var service=target.getService(serviceId);
                if(service!=null){
                    var ch=service.getCharacteristic(valueId);
                    if(ch!=null){state=5;label="Reading fixture";readAt=System.getTimer();ch.requestRead();}
                }
            }else if(state==5 && (target==null || !target.isConnected())){finish("Disconnected");}
        }catch(e){finish("Read setup error");}
        WatchUi.requestUpdate();
    }
    function readDone(ch,status,value){
        if(state!=5 || target==null || !ch.getUuid().equals(valueId)){return;}
        statusCode=status;
        if(status!=Ble.STATUS_SUCCESS || value==null){finish("Read error");return;}
        var expected=[0x42,0x47,0x54,0x50]b;
        if(value.size()!=expected.size()){finish("Wrong length");return;}
        for(var i=0;i<expected.size();i++){if(value[i]!=expected[i]){finish("Wrong data");return;}}
        samples++;readMs=elapsed(readAt);
        if(samples==3){finish("3/3 READ PASS");return;}
        try{readAt=System.getTimer();ch.requestRead();}catch(e){finish("Read error");}
    }
    function finish(message){
        var old=state;state=0;label=message;candidate=null;
        try{timer.stop();}catch(e){}
        if(old==2 || old==3){try{Ble.setScanState(Ble.SCAN_STATE_OFF);}catch(e){label="Scan stop error";}}
        if(target!=null){try{Ble.unpairDevice(target);target=null;}catch(e){label="Cleanup failed";}}
        WatchUi.requestUpdate();
    }
    function onHide() as Void{if(state!=0 || target!=null){finish("Stopped");}}
    function line(dc,y,s){dc.drawText(130,y,Graphics.FONT_XTINY,s,Graphics.TEXT_JUSTIFY_CENTER|Graphics.TEXT_JUSTIFY_VCENTER);}
    function onUpdate(dc as Graphics.Dc) as Void{
        dc.setColor(0xffddaa,Graphics.COLOR_BLACK);dc.clear();
        dc.setColor(0xffaa55,Graphics.COLOR_TRANSPARENT);dc.drawCircle(130,130,123);
        line(dc,34,"BGTP BLE LAB");line(dc,53,"v0.2.2 | FIXTURE ONLY");
        line(dc,78,label);line(dc,99,"Scan "+scanMs.format("%d")+" ms");
        line(dc,119,"Connect "+connectMs.format("%d")+" ms");line(dc,139,"Read "+readMs.format("%d")+" ms");
        line(dc,159,"Reads "+samples.format("%d")+"/3 | RSSI "+rssi.format("%d"));
        line(dc,179,"Status "+statusCode.format("%d"));line(dc,202,"START: "+(state==0?"test":"stop"));line(dc,221,"No medical data");
    }
}
class BenchEvents extends Ble.BleDelegate{
    var view;
    function initialize(v){BleDelegate.initialize();view=v;}
    function onProfileRegister(uuid as Ble.Uuid,status as Ble.Status) as Void{view.profile(uuid,status);}
    function onScanResults(results as Ble.Iterator) as Void{view.scans(results);}
    function onScanStateChange(mode as Ble.ScanState,status as Ble.Status) as Void{view.scanChanged(mode,status);}
    function onCharacteristicRead(ch as Ble.Characteristic,status as Ble.Status,value as Lang.ByteArray or Null) as Void{view.readDone(ch,status,value);}
}
class BenchInput extends WatchUi.BehaviorDelegate{
    var view;
    function initialize(v){BehaviorDelegate.initialize();view=v;}
    function onSelect() as Boolean{view.start();return true;}
    function onMenu() as Boolean{if(view.state==0 && view.target==null){var v=new LabView();WatchUi.pushView(v,new LabInput(v),WatchUi.SLIDE_UP);}return true;}
}

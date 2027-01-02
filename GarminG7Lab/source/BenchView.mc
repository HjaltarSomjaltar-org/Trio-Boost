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
    var scanMs=0; var connectMs=0; var readMs=0; var samples=0; var rssi=0; var statusCode=-1;
    var callbacks=0; var rx=0; var named=0; var fixtureName=0; var uuidRecords=0; var exact=0;
    var rawMatch=0; var errors=0; var profileAck=0; var scanAck=0; var stopAck=0;
    var fixtureBytes; var valueBytes; var selected=false; var nameCheck=0;
    var viewHidden=false; var closing=false; var hideCount=0; var showCount=0;
    var linked=false; var serviceSeen=false; var charSeen=false; var connEvents=0;
    function bytesEqual(a,b){
        if(a==null || b==null || a.size()!=b.size()){return false;}
        for(var i=0;i<a.size();i++){if(a[i]!=b[i]){return false;}}
        return true;
    }
    // Unique local fixture name, numeric character comparison; never general name fallback.
    function fixtureNameMatches(name){
        if(name==null){return false;}
        var chars=name.toCharArray();
        var expected=[66,71,55,81,52,50];
        if(chars.size()!=expected.size()){return false;}
        for(var i=0;i<expected.size();i++){if(chars[i].toNumber()!=expected[i]){return false;}}
        return true;
    }
    function hasFixtureBytes(raw){
        if(raw==null || fixtureBytes==null || raw.size()<fixtureBytes.size()){return false;}
        for(var i=0;i<=raw.size()-fixtureBytes.size();i++){
            var hit=true;
            for(var j=0;j<fixtureBytes.size();j++){
                if(raw[i+j]!=fixtureBytes[j]){hit=false;break;}
            }
            if(hit){return true;}
        }
        return false;
    }
    function initialize(){
        View.initialize();
        serviceId=Ble.stringToUuid("d14af680-8435-46ce-a2d9-530cbd330001");
        valueId=Ble.stringToUuid("d14af680-8435-46ce-a2d9-530cbd330002");
        fixtureBytes=serviceId.toByteArray();valueBytes=valueId.toByteArray();
        timer=new Timer.Timer(); delegate=new BenchEvents(self);
    }
    function elapsed(t){var d=System.getTimer().toLong()-t.toLong();if(d<0){d+=4294967296l;}return d;}
    function start(){
        if(state==6){confirmFixture();return;}
        if(state!=0){finish("Stopped");return;}
        if(target!=null){label="Cleanup failed";WatchUi.requestUpdate();return;}
        started=System.getTimer();scanMs=0;connectMs=0;readMs=0;samples=0;rssi=0;statusCode=-1;candidate=null;
        callbacks=0;rx=0;named=0;fixtureName=0;uuidRecords=0;exact=0;rawMatch=0;errors=0;profileAck=0;scanAck=0;stopAck=0;selected=false;nameCheck=0;
        hideCount=0;showCount=0;linked=false;serviceSeen=false;charSeen=false;connEvents=0;
        // Positive and negative controls before radio start.
        if(!fixtureNameMatches("BG7Q42")){label="Name check FAIL";WatchUi.requestUpdate();return;}
        if(fixtureNameMatches("BGTP") || fixtureNameMatches("BG7Q43") || fixtureNameMatches(null)){label="Name check FAIL";WatchUi.requestUpdate();return;}
        nameCheck=1;
        state=1;label="Registering";
        try{
            Ble.setDelegate(delegate);
            timer.start(method(:tick),250,true);
            if(registered){profileAck=1;scan();}else{Ble.registerProfile({:uuid=>serviceId,:characteristics=>[{:uuid=>valueId,:descriptors=>[]}]});}
        }catch(e){finish("Start error");}
        WatchUi.requestUpdate();
    }
    function scan(){state=2;label="Scanning fixture";Ble.setScanState(Ble.SCAN_STATE_SCANNING);}
    function profile(uuid,status){
        if(!bytesEqual(uuid.toByteArray(),fixtureBytes)){return;}
        profileAck=1;
        if(status==Ble.STATUS_SUCCESS){registered=true;}
        if(state!=1){return;}
        statusCode=status;
        if(!registered){finish("Profile error");return;}
        try{scan();}catch(e){finish("Scan error");}
    }
    function scans(results){
        if(state!=2){return;}
        callbacks++;
        try{
            var item=results.next();
            while(item!=null){
                rx++;
                var nameMatch=false; var serviceMatch=false;
                // Counters only, never retain unrelated names or advertisement bytes.
                try{
                    var name=item.getDeviceName();
                    if(name!=null && name.length()>0){
                        named++;
                        if(fixtureNameMatches(name)){fixtureName++;nameMatch=true;}
                    }
                }catch(e){errors++;}
                try{if(hasFixtureBytes(item.getRawData())){rawMatch++;}}catch(e){errors++;}
                try{
                    var ids=item.getServiceUuids(); var id=ids==null?null:ids.next();
                    if(id!=null){uuidRecords++;}
                    while(id!=null){
                        if(bytesEqual(id.toByteArray(),fixtureBytes)){serviceMatch=true;}
                        id=ids.next();
                    }
                }catch(e){errors++;}
                if(serviceMatch){exact++;}
                if(nameMatch || serviceMatch){
                    candidate=item;selected=true;rssi=item.getRssi();scanMs=elapsed(started);
                    state=3;label="Fixture found";Ble.setScanState(Ble.SCAN_STATE_OFF);return;
                }
                item=results.next();
            }
        }catch(e){errors++;finish("Iterator error");}
    }
    function scanChanged(mode,status){
        // Preserve the asynchronous stop acknowledgement after a timeout.
        if(state==0 && mode==Ble.SCAN_STATE_OFF && status==Ble.STATUS_SUCCESS){stopAck=1;WatchUi.requestUpdate();return;}
        if(state!=2 && state!=3){return;}
        statusCode=status;
        if(status!=Ble.STATUS_SUCCESS){finish("Scan state error");return;}
        if(mode==Ble.SCAN_STATE_SCANNING){scanAck=1;}
        if(mode==Ble.SCAN_STATE_OFF){stopAck=1;}
        if(state==3 && mode==Ble.SCAN_STATE_OFF && candidate!=null && selected){
            state=6;label="Confirm BG7Q42";started=System.getTimer();WatchUi.requestUpdate();
        }
    }
    function confirmFixture(){
        if(state!=6 || candidate==null || !selected || stopAck!=1){finish("No fixture");return;}
        // Explicit second START; only the selected ephemeral test peripheral.
        try{
            state=4;label="Connecting";pairedAt=System.getTimer();started=pairedAt;
            var handle=Ble.pairDevice(candidate);
            if(state!=4){if(handle!=null){Ble.unpairDevice(handle);}return;}
            target=handle;candidate=null;selected=false;
            if(target==null){finish("Pair error");}
        }catch(e){finish("Pair error");}
    }
    function tick(){
        if(state==0){return;}
        if(elapsed(started)>45000){
            var reason="Read timeout";
            if(state==1){reason="Profile timeout";}else if(state==2){reason="Scan timeout";}else if(state==3){reason="Stop timeout";}else if(state==4){reason=linked?"GATT timeout":"Link timeout";}else if(state==6){reason="Confirm timeout";}
            finish(reason);return;
        }
        if(viewHidden || closing){return;}
        try{
            if(state==4 && target!=null && target.isConnected()){
                if(!linked){linked=true;connectMs=elapsed(pairedAt);}
                var service=target.getService(serviceId);
                label="Verify test service";
                if(service!=null){
                    serviceSeen=true;
                    var ch=service.getCharacteristic(valueId);
                    if(ch!=null && bytesEqual(ch.getUuid().toByteArray(),valueBytes)){charSeen=true;state=5;label="Reading fixture";readAt=System.getTimer();ch.requestRead();}
                }
            }else if(state==5 && (target==null || !target.isConnected())){finish("Disconnected");}
        }catch(e){finish("Read setup error");}
        WatchUi.requestUpdate();
    }
    function readDone(ch,status,value){
        if(viewHidden || closing || state!=5 || target==null || !bytesEqual(ch.getUuid().toByteArray(),valueBytes)){return;}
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
        var old=state;state=0;label=message;candidate=null;selected=false;
        try{timer.stop();}catch(e){}
        if(old==2 || old==3){try{Ble.setScanState(Ble.SCAN_STATE_OFF);}catch(e){label="Scan stop error";}}
        if(target!=null){try{Ble.unpairDevice(target);target=null;}catch(e){label="Cleanup failed";}}
        if(!viewHidden && !closing){WatchUi.requestUpdate();}
    }
    function connectionEvent(){if(state==4 || state==5){connEvents++;}}
    function onHide() as Void{
        viewHidden=true;
        if(state==4){hideCount++;return;}
        if(state!=0 || target!=null){finish("Stopped");}
    }
    function onShow() as Void{
        viewHidden=false;
        if(state==4){showCount++;tick();}
    }
    function shutdown(){closing=true;finish("Stopped");}
    function cancel(){if(state!=0 || target!=null){finish("Stopped");}}
    function line(dc,y,s){dc.drawText(130,y,Graphics.FONT_XTINY,s,Graphics.TEXT_JUSTIFY_CENTER|Graphics.TEXT_JUSTIFY_VCENTER);}
    function onUpdate(dc as Graphics.Dc) as Void{
        dc.setColor(0xffddaa,Graphics.COLOR_BLACK);dc.clear();
        dc.setColor(0xffaa55,Graphics.COLOR_TRANSPARENT);dc.drawCircle(130,130,123);
        line(dc,29,"BGTP BLE LAB 0.2.5");
        line(dc,48,label);
        line(dc,68,"Prof "+profileAck.format("%d")+" | Scan "+scanAck.format("%d")+" | Off "+stopAck.format("%d"));
        line(dc,87,"Rx "+rx.format("%d")+" | CB "+callbacks.format("%d"));
        line(dc,106,"Named "+named.format("%d")+" | Fixture "+fixtureName.format("%d"));
        line(dc,125,"UUID "+uuidRecords.format("%d")+" | Exact "+exact.format("%d"));
        line(dc,144,"Hide "+hideCount.format("%d")+" | Show "+showCount.format("%d")+" | CB "+connEvents.format("%d"));
        line(dc,163,"Link "+connectMs.format("%d")+" | Read "+readMs.format("%d")+" ms");
        line(dc,182,"Reads "+samples.format("%d")+"/3 | Status "+statusCode.format("%d"));
        line(dc,202,state==6?"START: confirm":(state==0?"START: test":"START: stop"));line(dc,222,"Svc "+(serviceSeen?"Y":"N")+" | Char "+(charSeen?"Y":"N")+" | Err "+errors.format("%d"));

    }
}
class BenchEvents extends Ble.BleDelegate{
    var view;
    function initialize(v){BleDelegate.initialize();view=v;}
    function onProfileRegister(uuid as Ble.Uuid,status as Ble.Status) as Void{view.profile(uuid,status);}
    function onScanResults(results as Ble.Iterator) as Void{view.scans(results);}
    function onScanStateChange(mode as Ble.ScanState,status as Ble.Status) as Void{view.scanChanged(mode,status);}
    function onConnectedStateChanged(device as Ble.Device,state as Ble.ConnectionState) as Void{view.connectionEvent();}
    function onCharacteristicRead(ch as Ble.Characteristic,status as Ble.Status,value as Lang.ByteArray or Null) as Void{view.readDone(ch,status,value);}
}
class BenchInput extends WatchUi.BehaviorDelegate{
    var view;
    function initialize(v){BehaviorDelegate.initialize();view=v;}
    function onSelect() as Boolean{view.start();return true;}
    function onBack() as Boolean{view.cancel();return false;}
    function onMenu() as Boolean{if(view.state==0 && view.target==null){var v=new LabView();WatchUi.pushView(v,new LabInput(v),WatchUi.SLIDE_UP);}return true;}
}

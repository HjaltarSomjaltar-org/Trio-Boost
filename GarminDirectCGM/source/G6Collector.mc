// Asynchronous BLE foreground/short background read. No session mutations.
import Toybox.Lang;
using Toybox.BluetoothLowEnergy as Ble;
using Toybox.Cryptography;
using Toybox.Background;
using Toybox.Application;
using Toybox.Time;
using Toybox.System;

(:background)
module DirectBleProfiles { var registered=false; }

(:background)
class G6Collector extends Ble.BleDelegate {
    var serviceId; var authId; var controlId; var cccdId;
    var device=null; var auth=null; var control=null;
    var token=null; var anchor=null; var stage=0;
    var resultCallback=null; var allowBond=false; var active=false;
    // Foreground bench diagnostics; no identifiers, glucose or protocol payloads.
    var traceStage=0; var traceStart=0; var traceAt=0; var traceEnd=null;
    var traceRows=[]; var traceReason=""; var traceConnected=false;
    var traceBleStatus=null; var traceBleEvent=""; var traceEvent="";
    var peerVerified=false; var authReply="None";
    function elapsedMs(from,until) {
        var delta=until.toLong()-from.toLong();
        if(delta<0){delta+=4294967296l;}
        return delta;
    }
    function traceElapsed() {return elapsedMs(traceStart,traceEnd==null?System.getTimer():traceEnd);}
    function traceStageElapsed() {return elapsedMs(traceAt,traceEnd==null?System.getTimer():traceEnd);}
    function markStage(nextStage) {
        if(allowBond){
            var now=System.getTimer();
            if(traceStage!=0){traceRows.add([traceStage,elapsedMs(traceAt,now)]);}
            traceAt=now;traceStage=nextStage;
        }
        stage=nextStage;
    }
    function noteEvent(eventName,bleStatus) {
        if(!allowBond){return;}
        traceEvent=eventName;
        if(bleStatus!=null){traceBleEvent=eventName;traceBleStatus=bleStatus;}
    }
    // Foreground bench view already displays markStage(); avoid synchronous
    // persistent object-store writes in the critical BLE callback path.
    // Preserve the background status behavior.
    function intermediateStatus(message) {
        if(!allowBond){DirectStore.setStatus(message);}
    }
    function initialize(callback,bond) {
        BleDelegate.initialize();
        resultCallback=callback; allowBond=bond;
        serviceId=Ble.stringToUuid("F8083532-849E-531C-C594-30F1F86A4EA5");
        authId=Ble.stringToUuid("F8083535-849E-531C-C594-30F1F86A4EA5");
        controlId=Ble.stringToUuid("F8083534-849E-531C-C594-30F1F86A4EA5");
        cccdId=Ble.cccdUuid();
    }
    function start() {
        active=true;
        if(allowBond){traceStart=System.getTimer();traceAt=traceStart;traceStage=0;traceEnd=null;traceRows=[];traceConnected=false;traceReason="";traceBleStatus=null;traceBleEvent="";traceEvent="";peerVerified=false;authReply="None";}
        markStage(1);
        if(DirectProtocol.scanOnly() || !DirectProtocol.configured()) { finish("Configure ID and spare slot",null);return; }
        intermediateStatus("Registering BLE");
        try {
            Ble.setDelegate(self);
            if(DirectBleProfiles.registered){markStage(2); intermediateStatus("Scanning for G6"); Ble.setScanState(Ble.SCAN_STATE_SCANNING);return;}
            Ble.registerProfile({:uuid=>serviceId,:characteristics=>[
                {:uuid=>authId,:descriptors=>[cccdId]},
                {:uuid=>controlId,:descriptors=>[cccdId]}]});
        } catch(e) {finish("BLE profile unavailable",null);}
    }
    function cancel() { if(active){finish("Scan stopped",null);} }
    function finish(reason,row) {
        if(!active){return;}
        if(allowBond){traceEnd=System.getTimer();traceReason=reason;}
        active=false; stage=0;
        try {Ble.setScanState(Ble.SCAN_STATE_OFF);}catch(e){}
        if(device!=null){try{Ble.unpairDevice(device);}catch(e){} device=null;}
        try{Ble.setDelegate(null);}catch(e){}
        if(row==null){DirectStore.reject(reason);} else if(!DirectStore.record(row)){row=null;}
        if(resultCallback!=null){resultCallback.invoke(row);}
    }
    function onProfileRegister(uuid,status) as Void {
        if(!active || stage!=1){return;}
        noteEvent("Profile",status);
        if(status!=Ble.STATUS_SUCCESS){finish("BLE profile error",null);return;}
        DirectBleProfiles.registered=true; markStage(2); intermediateStatus("Scanning for G6");
        try{Ble.setScanState(Ble.SCAN_STATE_SCANNING);}catch(e){finish("Scan unavailable",null);}
    }
    function onScanResults(results) as Void {
        if(!active || stage!=2){return;}
        if(DirectProtocol.scanOnly()){finish("Scan-only enabled",null);return;}
        var r=results.next();
        while(r!=null) {
            var n=r.getDeviceName();
            var id=DirectProtocol.id();
            // Require explicit Dexcom name and the known ID suffix; full ID
            // subsequently verified by the challenge hash.
            if(n!=null && n.length()>=8 && n.substring(0,6).toUpper().equals("DEXCOM") &&
                n.substring(n.length()-2,n.length()).toUpper().equals(id.substring(4,6))) {
                markStage(3); intermediateStatus("Connecting");
                try{
                    Ble.setScanState(Ble.SCAN_STATE_OFF);
                    device=Ble.pairDevice(r);
                    if(device==null){finish("Connection refused",null);}
                }catch(e){finish("Connection failed",null);}
                return;
            }
            r=results.next();
        }
    }
    function onScanStateChange(state,status) as Void {
        if(active && stage==2){noteEvent("Scan",status);}
        if(active && stage==2 && status!=Ble.STATUS_SUCCESS){finish("BLE scan failed",null);}
    }
    function onConnectedStateChanged(d,state) as Void {
        if(!active){return;}
        if(DirectProtocol.scanOnly()){finish("Scan-only enabled",null);return;}
        if(state==Ble.CONNECTION_STATE_CONNECTED){if(allowBond){traceConnected=true;}noteEvent("Connected",null);}
        if(state==Ble.CONNECTION_STATE_DISCONNECTED){noteEvent("Disconnected",null);}
        if(state==Ble.CONNECTION_STATE_DISCONNECTED && stage>=3){finish("Disconnected before reading",null);return;}
        if(state!=Ble.CONNECTION_STATE_CONNECTED || stage!=3){return;}
        device=d;
        try {
            var service=d.getService(serviceId);
            if(service==null){finish("G6 service missing",null);return;}
            auth=service.getCharacteristic(authId); control=service.getCharacteristic(controlId);
            if(auth==null || control==null){finish("G6 characteristics missing",null);return;}
            var desc=auth.getDescriptor(cccdId);
            if(desc==null){finish("Auth indication unavailable",null);return;}
            markStage(4); intermediateStatus("Authenticating");
            desc.requestWrite([2,0]b);
        }catch(e){finish("G6 service error",null);}
    }
    function writeAuth(data) {
        auth.requestWrite(data,{:writeType=>Ble.WRITE_TYPE_WITH_RESPONSE});
    }
    function writeRead(op) {
        var cmd=DirectProtocol.command(op);
        if(cmd==null){finish("Read command rejected",null);return;}
        control.requestWrite(cmd,{:writeType=>Ble.WRITE_TYPE_WITH_RESPONSE});
    }
    function subscribeControl() {
        var desc=control.getDescriptor(cccdId);
        if(desc==null){finish("Control indication unavailable",null);return;}
        markStage(8); intermediateStatus("Subscribing control"); desc.requestWrite([2,0]b);
    }
    function onDescriptorWrite(desc,status) as Void {
        if(!active){return;}
        if(DirectProtocol.scanOnly()){finish("Scan-only enabled",null);return;}
        noteEvent("Descriptor",status);
        if(status!=Ble.STATUS_SUCCESS){finish("Indication or bond failed",null);return;}
        try {
            var u=desc.getCharacteristic().getUuid();
            if(stage==4 && u.equals(authId)){
                token=Cryptography.randomBytes(8);
                var request=[0x01]b; request.addAll(token); request.add(DirectProtocol.slot());
                markStage(5); intermediateStatus("Waiting for challenge"); writeAuth(request);
            } else if(stage==8 && u.equals(controlId)){
                markStage(9); intermediateStatus("Reading transmitter time");
                writeRead(0x24);
            }
        }catch(e){finish("BLE indication error",null);}
    }
    function onCharacteristicWrite(ch,status) as Void {
        if(!active){return;}
        if(DirectProtocol.scanOnly()){finish("Scan-only enabled",null);return;}
        noteEvent("Write",status);
        if(status!=Ble.STATUS_SUCCESS){finish("BLE request declined",null);return;}
        try{
            if(ch.getUuid().equals(authId) && stage==71) {
                markStage(72); writeAuth([0x07]b);
            } else if(ch.getUuid().equals(authId) && stage==72){
                // Only a manually started bench connection can request a bond.
                subscribeControl();
            }
        }catch(e){finish("Pairing failed",null);}
    }
    function onCharacteristicChanged(ch,d) as Void {
        if(!active || d==null || d.size()==0){return;}
        if(DirectProtocol.scanOnly()){finish("Scan-only enabled",null);return;}
        noteEvent("Indication",null);
        try {
            var u=ch.getUuid();
            if(u.equals(authId) && stage==5 && d[0]==0x03){
                if(d.size()!=17 || !DirectProtocol.same(d.slice(1,9),DirectProtocol.hash(token))){
                    finish("ID authentication mismatch",null);return;
                }
                if(allowBond){peerVerified=true;}
                var answer=[0x04]b; answer.addAll(DirectProtocol.hash(d.slice(9,17)));
                markStage(6); intermediateStatus("Verifying identity"); writeAuth(answer);
            } else if(u.equals(authId) && stage==6 && d[0]==0x05){
                if(allowBond){authReply=d.size()<3?"Invalid":(d[1]==1?"Accepted":"Rejected");}
                if(d.size()<3 || d[1]!=1){finish("Authentication rejected",null);return;}
                if(d[2]==1){subscribeControl();}
                else if(allowBond){
                    markStage(71); intermediateStatus("Pairing spare test slot");
                    writeAuth([0x06,60]b);
                } else {finish("Manual bench pairing required",null);}
            } else if(u.equals(controlId) && stage==9 && d[0]==0x25){
                anchor=DirectProtocol.clock(d);
                if(anchor==null){finish("Invalid or inactive sensor session",null);return;}
                markStage(10); intermediateStatus("Reading G6 glucose");
                writeRead(0x4e);
            } else if(u.equals(controlId) && stage==10 && d[0]==0x4f){
                var row=DirectProtocol.glucose(d,anchor);
                finish(row==null?"Invalid or stale sensor sample":"Direct G6",row);
            }
        }catch(e){finish("Protocol error",null);}
    }
}

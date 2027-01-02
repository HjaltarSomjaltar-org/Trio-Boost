import Toybox.Lang;
using Toybox.Application;
using Toybox.Graphics;
using Toybox.Time;
using Toybox.Timer;
using Toybox.WatchUi;

class DirectView extends WatchUi.View {
    var collector=null; var timer=null; var started=0;
    var active=false; var diagnostic=null; var diagnosticElapsed=0;
    const GOLD=0xffaa55; const CREAM=0xffffaa; const MINT=0x00ffaa;
    function initialize(){View.initialize();}
    function onShow() as Void {
        timer=new Timer.Timer();timer.start(method(:tick),1000,true);
    }
    function onHide() as Void {
        if(timer!=null){timer.stop();timer=null;}
        if(active && collector!=null){collector.cancel();}
    }
    function tick(){
        if(active && diagnostic==null && DirectProtocol.scanOnly()){collector.cancel();}
        if(active && diagnostic!=null && diagnostic.active && Time.now().value()-started>=345){diagnostic.timeout();}
        else if(active && diagnostic==null && Time.now().value()-started>345){collector.cancel();}
        WatchUi.requestUpdate();
    }
    function select() {
        if(active){collector.cancel();return;}
        if(DirectProtocol.scanOnly()){
            active=true;started=Time.now().value();diagnosticElapsed=0;
            diagnostic=new ScanDiagnostics(method(:diagnosticDone));collector=diagnostic;
            diagnostic.start();WatchUi.requestUpdate();return;
        }
        diagnostic=null;
        if(!DirectProtocol.configured()){DirectStore.setStatus("Set ID and spare slot");WatchUi.requestUpdate();return;}
        // Explicit START is the only first-time experimental pairing action.
        active=true;started=Time.now().value();
        collector=new G6Collector(method(:done),true);collector.start();
        WatchUi.requestUpdate();
    }
    function diagnosticDone(row) {diagnosticElapsed=Time.now().value()-started;active=false;WatchUi.requestUpdate();}
    function done(row) {
        active=false;
        if(row!=null && DirectStore.fresh(DirectStore.latest())){
            Application.Storage.setValue("benchVerified",{"id"=>DirectProtocol.id(),"slot"=>DirectProtocol.slot()});
            Application.getApp().configureBackground();
        }
        WatchUi.requestUpdate();
    }
    function display(d,mmol) {
        if(d<=39){return "LO";} if(d>=401){return "HI";}
        return mmol?(d/18.0).format("%.1f"):d.format("%d");
    }
    function trend(v) {
        if(v==null){return "--";}
        if(v>=30){return "Up fast";} if(v>=10){return "Rising";}
        if(v<=-30){return "Down fast";} if(v<=-10){return "Falling";} return "Steady";
    }
    function glucoseColor(v) {
        if(v<70){return 0xff5555;} if(v<90){return 0xffaa00;}
        if(v<=140){return MINT;} if(v<=180){return 0x00ffff;} return 0x55aaff;
    }
    function label(dc,x,y,txt,font,col) {
        dc.setColor(col,Graphics.COLOR_TRANSPARENT);
        dc.drawText(x,y,font,txt,Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
    function count(value) {return value.format("%d");}
    function drawDiagnostic(dc) {
        var d=diagnostic;
        var secs=active?Time.now().value()-started:diagnosticElapsed;
        if(secs>345){secs=345;}
        var state=d==null?"Ready":d.status;
        label(dc,130,64,"SCAN ONLY | "+state,Graphics.FONT_XTINY,MINT);
        label(dc,130,81,"Rx "+(d==null?"0":count(d.reports))+" | No name "+(d==null?"0":count(d.unnamed)),Graphics.FONT_XTINY,CREAM);
        label(dc,130,98,"Raw "+(d==null?"0":count(d.rawPresent))+" | Empty "+(d==null?"0":count(d.rawEmpty)),Graphics.FONT_XTINY,CREAM);
        label(dc,130,115,"UUID "+(d==null?"0":count(d.uuidPresent))+" | Err "+(d==null?"0":count(d.uuidErrors)),Graphics.FONT_XTINY,CREAM);
        label(dc,130,132,"Dexcom "+(d==null?"0":count(d.dexNames))+" | FEBC "+(d==null?"0":count(d.serviceHits)),Graphics.FONT_XTINY,CREAM);
        label(dc,130,149,"FEBC no name "+(d==null?"0":count(d.unnamedServiceHits))+" | ID "+(d==null?"0":count(d.targetHits)),Graphics.FONT_XTINY,CREAM);
        label(dc,130,166,"Best RSSI "+(d==null || d.bestRssi==null?"--":count(d.bestRssi)+" dBm"),Graphics.FONT_XTINY,CREAM);
        label(dc,130,183,"Seen "+(d==null?"0":count(d.uniqueCount)+(d.uniqueOverflow?"+":""))+" | Other err "+(d==null?"0":count(d.otherErrors())),Graphics.FONT_XTINY,CREAM);
        label(dc,130,200,count(secs)+" / 345 s",Graphics.FONT_XTINY,0xaaaaaa);
        label(dc,130,217,active?"START: stop":"START: scan",Graphics.FONT_TINY,GOLD);
        label(dc,130,234,"No connection",Graphics.FONT_XTINY,0xaaaaaa);
    }
    function stageLabel(number) {
        if(number==1){return "Profile";}
        if(number==2){return "Scan";}
        if(number==3){return "Connect";}
        if(number==4){return "Auth subscribe";}
        if(number==5){return "Challenge";}
        if(number==6){return "Verify identity";}
        if(number==71 || number==72){return "Bench bond";}
        if(number==8){return "Control subscribe";}
        if(number==9){return "Sensor time";}
        if(number==10){return "Sample";}
        return "Idle";
    }
    function secondsText(ms) {return (ms/1000.0).format("%.2f")+"s";}
    function drawBenchTrace(dc) {
        var c=collector;
        label(dc,130,65,active?"BENCH | RUNNING":"BENCH | ENDED",Graphics.FONT_XTINY,MINT);
        label(dc,130,84,stageLabel(c.traceStage)+" "+secondsText(c.traceStageElapsed()),Graphics.FONT_TINY,CREAM);
        label(dc,130,101,"Total "+secondsText(c.traceElapsed())+" | Linked "+(c.traceConnected?"Y":"N"),Graphics.FONT_XTINY,CREAM);
        label(dc,130,118,"Peer "+(c.peerVerified?"OK":"--")+" | Auth "+c.authReply,Graphics.FONT_XTINY,CREAM);
        label(dc,130,135,"BLE "+(c.traceBleStatus==null?"--":c.traceBleEvent+" "+count(c.traceBleStatus)),Graphics.FONT_XTINY,CREAM);
        var rows=c.traceRows;
        for(var i=0;i<3;i++){
            var idx=rows.size()-3+i;
            if(idx>=0){
                var item=rows[idx];
                label(dc,130,152+i*16,stageLabel(item[0])+" "+secondsText(item[1]),Graphics.FONT_XTINY,CREAM);
            }
        }
        label(dc,130,202,active?"START: stop":c.traceReason,Graphics.FONT_XTINY,GOLD);
        label(dc,130,218,active?"Separate sensor only":"START: bench test",Graphics.FONT_XTINY,CREAM);
        label(dc,130,234,"Not for treatment",Graphics.FONT_XTINY,0xaaaaaa);
    }
    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(CREAM,0x000000);dc.clear();
        dc.setColor(GOLD,Graphics.COLOR_TRANSPARENT);dc.drawCircle(130,130,123);
        label(dc,130,29,"BGTP DIRECT",Graphics.FONT_TINY,GOLD);
        label(dc,130,46,"v0.1.4 | BENCH ONLY",Graphics.FONT_XTINY,CREAM);
        if(DirectProtocol.scanOnly() || diagnostic!=null){drawDiagnostic(dc);return;}
        if(collector!=null && collector instanceof G6Collector && (active || collector.traceReason!="Direct G6")){drawBenchTrace(dc);return;}
        var row=DirectStore.latest();
        var fresh=DirectStore.fresh(row);
        var mmol=Application.Properties.getValue("mmol")==true;
        var col=fresh?glucoseColor(row["bg"]):0xaaaaaa;
        label(dc,130,80,fresh?display(row["bg"],mmol):"--",Graphics.FONT_NUMBER_HOT,col);
        var age=row==null?null:Time.now().value().toLong()-row["time"];
        label(dc,130,105,(mmol?"mmol/L":"mg/dL")+(age==null || age<0?" | --":" | "+(age/60).toNumber().format("%d")+"m"),Graphics.FONT_TINY,col);
        label(dc,130,122,fresh?trend(row["trend"]):"No current reading",Graphics.FONT_XTINY,col);
        var rows=Application.Storage.getValue("history");
        if(row!=null && rows!=null){
            var end=Time.now().value().toLong();var begin=end-10800;
            var px=null;var py=null;var pt=null;
            dc.setColor(0x555555,Graphics.COLOR_TRANSPARENT);
            dc.drawLine(43,181,217,181);
            for(var i=0;i<rows.size();i++){
                var d=rows[i];
                if(d[0]<begin || d[0]>end){continue;}
                var x=43+((d[0]-begin)*174.0/10800).toNumber();
                var y=180-((d[1]-39)*42.0/362).toNumber();
                dc.setColor(glucoseColor(d[1]),Graphics.COLOR_TRANSPARENT);
                if(px!=null && d[0]-pt<=600){dc.drawLine(px,py,x,y);}
                dc.fillCircle(x,y,2);px=x;py=y;pt=d[0];
            }
        }
        label(dc,130,191,DirectStore.status(),Graphics.FONT_XTINY,CREAM);
        label(dc,130,208,active?"START: stop":"START: test G6",Graphics.FONT_TINY,GOLD);
        label(dc,130,225,"Not for treatment",Graphics.FONT_XTINY,0xaaaaaa);
    }
}
class DirectInput extends WatchUi.BehaviorDelegate {
    var view;
    function initialize(v){BehaviorDelegate.initialize();view=v;}
    function onSelect() as Boolean { view.select();return true; }
}

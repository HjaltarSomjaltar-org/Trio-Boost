import Toybox.Lang;
using Toybox.Application;
using Toybox.Graphics;
using Toybox.Time;
using Toybox.Timer;
using Toybox.WatchUi;

class DirectView extends WatchUi.View {
    var collector=null; var timer=null; var started=0;
    var active=false;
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
        if(active && Time.now().value()-started>345){collector.cancel();}
        WatchUi.requestUpdate();
    }
    function select() {
        if(active){collector.cancel();return;}
        if(!DirectProtocol.configured()){DirectStore.setStatus("Set ID and spare slot");WatchUi.requestUpdate();return;}
        // Explicit START is the only first-time experimental pairing action.
        active=true;started=Time.now().value();
        collector=new G6Collector(method(:done),true);collector.start();
        WatchUi.requestUpdate();
    }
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
    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(CREAM,0x000000);dc.clear();
        dc.setColor(GOLD,Graphics.COLOR_TRANSPARENT);dc.drawCircle(130,130,123);
        label(dc,130,24,"BGTP DIRECT CGM",Graphics.FONT_TINY,GOLD);
        label(dc,130,41,"G6 | TEST ONLY",Graphics.FONT_XTINY,CREAM);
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
        label(dc,130,191,active?"Scan in progress":DirectStore.status(),Graphics.FONT_XTINY,CREAM);
        label(dc,130,208,active?"START: stop":"START: test G6",Graphics.FONT_TINY,GOLD);
        label(dc,130,225,"Not for treatment",Graphics.FONT_XTINY,0xaaaaaa);
    }
}
class DirectInput extends WatchUi.BehaviorDelegate {
    var view;
    function initialize(v){BehaviorDelegate.initialize();view=v;}
    function onSelect() as Boolean { view.select();return true; }
}

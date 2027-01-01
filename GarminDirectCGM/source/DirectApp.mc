import Toybox.Lang;
using Toybox.Application;
using Toybox.Background;
using Toybox.System;
using Toybox.Time;
using Toybox.WatchUi;

(:background)
class DirectApp extends Application.AppBase {
    function initialize(){AppBase.initialize();}
    function onStart(state as Dictionary?) as Void { configureBackground(); }
    function onStop(state as Dictionary?) as Void {}
    function getInitialView() {
        var view=new DirectView();
        return [view,new DirectInput(view)];
    }
    function getServiceDelegate(){return [new DirectService()];}
    function onSettingsChanged() as Void {
        configureBackground();
        WatchUi.requestUpdate();
    }
    function onBackgroundData(data) as Void { WatchUi.requestUpdate(); }
    function configureBackground() {
        var verified=Application.Storage.getValue("benchVerified");
        if(!DirectProtocol.scanOnly() && DirectProtocol.configured() && DirectStore.matches(verified) &&
            Application.Properties.getValue("backgroundEnabled")==true) {
            Background.registerForTemporalEvent(new Time.Duration(300));
        } else {
            Background.deleteTemporalEvent();
        }
    }
}

(:background)
class DirectService extends System.ServiceDelegate {
    var collector=null;
    function initialize(){ServiceDelegate.initialize();}
    function onTemporalEvent() as Void {
        // Never initiate first-time bonding in background.
        if(DirectProtocol.scanOnly() || !DirectProtocol.configured() || Application.Properties.getValue("backgroundEnabled")!=true ||
            !DirectStore.matches(Application.Storage.getValue("benchVerified"))){
            Background.exit(null);return;
        }
        collector=new G6Collector(method(:done),false);
        collector.start();
        // Garmin bounds background execution to 30s. No continuous scanning.
    }
    function done(row) { Background.exit(null); }
}

import Toybox.Lang;
using Toybox.Application;
using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.System;
using Toybox.Activity;
using Toybox.ActivityMonitor;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.Math;

// 260x260 fenix7, using the native 64-color MIP palette.
// Display only: no change to Trio insulin delivery or the upstream activity transmitter.
class BoostFaceView extends WatchUi.WatchFace {
    var CREAM = 0xFFAA55; // stronger native MIP gold; configurable neutral text
    const TITANIUM = 0xAAAAAA; // muted / stale data
    const GOLD = 0xFFAA55; // native MIP warm metal trim
    const GREEN = 0x55FF55;
    const AMBER = 0xFFAA00;
    const RED = 0xFF5555;
    const BLACK = 0x000000;
    const HEART_CORAL = 0xFF5555; // Trio dark #FF6267, nearest native MIP color
    const STEPS_MINT = 0x55FFAA; // Trio dark #43DDC2, nearest native MIP color
    const VC = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

    function initialize() { WatchFace.initialize(); }
    function onLayout(dc as Graphics.Dc) as Void {}
    function onShow() as Void {}

    // Fixed points are in native Fenix 7 pixels.
    function fontAt(px, bold, fallback) {
        if (Graphics has :getVectorFont) {
            var faces = bold ? ["RobotoCondensedBold", "RobotoBold"] : ["RobotoCondensedRegular", "RobotoRegular"];
            var f = Graphics.getVectorFont({:face => faces, :size => px});
            if (f != null) { return f; }
        }
        return fallback;
    }

    // Test the whole measured text box against the circular active display,
    // not just its horizontal width. A 3px inset protects the edge on-device.
    function fitsLabel(dc, x, y, msg, f, maxWidth) as Boolean {
        var dims = dc.getTextDimensions(msg, f);
        var cx = dc.getWidth() / 2.0;
        var cy = dc.getHeight() / 2.0;
        var r = (cx < cy ? cx : cy) - 3.0;
        var dx = (x > cx ? x - cx : cx - x) + dims[0] / 2.0 + 1.0;
        var dy = (y > cy ? y - cy : cy - y) + dims[1] / 2.0 + 1.0;
        return dims[0] <= maxWidth && dx * dx + dy * dy <= r * r;
    }

    function label(dc, x, y, msg, px, minPx, maxWidth, col, bold, fallback) as Void {
        var f = fontAt(px, bold, fallback);
        var size = px;
        while (!fitsLabel(dc, x, y, msg, f, maxWidth) && size > minPx) {
            size -= 1;
            f = fontAt(size, bold, fallback);
        }
        // Never clip a safety/Boost message into a misleading partial statement.
        if (!fitsLabel(dc, x, y, msg, f, maxWidth)) {
            f = Graphics.FONT_XTINY;
        }
        if (!fitsLabel(dc, x, y, msg, f, maxWidth)) {
            msg = "See Trio";
        }
        if (!fitsLabel(dc, x, y, msg, f, maxWidth)) {
            msg = "--";
        }
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, f, msg, VC);
    }

    function ring(dc, x, y, r, color) as Void {
        // Filled outer/inner circles guarantee a consistent thick hollow 5 px stroke.
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r);
        dc.setColor(BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r - 5);
    }

    function rule(dc,x1,y1,x2,y2) as Void {
        dc.setPenWidth(y1 == y2 && (x2-x1) >= 100 ? 2 : 1);
        dc.setColor(GOLD,Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x1,y1,x2,y2);
        dc.setPenWidth(1);
    }

    // Three interlocking rounded lobes, drawn in pixels to avoid asset scaling.
    function boostMark(dc,x,y) as Void {
        dc.setColor(CREAM,Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        for (var k = 0; k < 3; k++) {
            var a = (k*120.0-90.0)*Math.PI/180.0;
            var ca = Math.cos(a); var sa = Math.sin(a);
            var cx = x+5*ca; var cy = y+5*sa;
            var prevX = (cx+9*ca).toNumber();
            var prevY = (cy+9*sa).toNumber();
            for (var j = 1; j <= 24; j++) {
                var t = j*2*Math.PI/24.0;
                var u = 9*Math.cos(t); var v = 4.5*Math.sin(t);
                var nextX = (cx+u*ca-v*sa).toNumber();
                var nextY = (cy+u*sa+v*ca).toNumber();
                dc.drawLine(prevX,prevY,nextX,nextY);
                prevX = nextX; prevY = nextY;
            }
        }
        dc.setPenWidth(1);
    }

    // Bound text to its own dashboard row and the circular display.
    function boxFits(dc, x, y, msg, f, maxWidth, maxHeight) as Boolean {
        var dims = dc.getTextDimensions(msg, f);
        return dims[1] <= maxHeight && fitsLabel(dc,x,y,msg,f,maxWidth);
    }

    function boxLabel(dc,x,y,msg,px,minPx,maxWidth,maxHeight,col,bold,fallback,isMessage) as Void {
        var size = px;
        var f = fontAt(size,bold,fallback);
        while (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight) && size > minPx) {
            size -= 1;
            f = fontAt(size,bold,fallback);
        }
        // Fenix 7 can fall back to bitmap fonts; try useful intermediate sizes
        // before the tiny font instead of shrinking the entire dashboard.
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight) &&
            (fallback == Graphics.FONT_NUMBER_HOT || fallback == Graphics.FONT_NUMBER_MEDIUM)) {
            f = Graphics.FONT_NUMBER_MEDIUM;
        }
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) { f = Graphics.FONT_SMALL; }
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) { f = Graphics.FONT_TINY; }
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) { f = Graphics.FONT_XTINY; }
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) {
            msg = isMessage ? "See Trio" : "--";
        }
        if (boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) {
            dc.setColor(col,Graphics.COLOR_TRANSPARENT);
            dc.drawText(x,y,f,msg,VC);
        }
    }

    // Fixed-height, display-only numeric glyphs, rasterized from the freely
    // licensed DejaVu Sans Condensed Bold typeface. Native pixel runs avoid
    // watch firmware font fallback and oversized line-height metrics.
    var numericGlyphs = {
        "0" => [21, [3584,32704,131056,262136,524284,523260,1040638,1032446,1032318,2080895,2080895,2080895,2080895,2064511,2064511,2064511,2064511,2064511,2080895,2080895,2080895,2080895,1032318,1040638,1040638,524284,524284,262136,131056,32704,1024]],
        "1" => [19, [0,8184,8191,8191,8191,8191,8143,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,8128,524287,524287,524287,524287,524287,0]],
        "2" => [19, [1984,16380,65535,131071,262143,262015,261127,522241,520192,520192,520192,258048,260096,260096,130048,65024,32512,16256,8128,4064,2032,1016,508,254,262143,524287,524287,524287,524287,524287,0]],
        "3" => [20, [3968,65532,131068,262140,524284,523900,520196,1044480,1040384,516096,520192,520192,261632,131040,65504,131040,262112,523776,1044480,1040384,1040384,1040384,1040384,1040384,1044487,524287,524287,262143,131071,32764,896]],
        "4" => [21, [0,261120,261632,261632,261888,262016,262016,262080,261088,261088,260592,260592,260344,260220,260220,260158,260158,260127,260111,2097151,2097151,2097151,2097151,2097151,2097151,260096,260096,260096,260096,260096,0]],
        "5" => [20, [0,262142,262142,262142,262142,262142,62,62,62,62,1854,32766,65534,131070,262142,524286,522246,520192,520192,516096,1040384,516096,520192,520193,522247,262143,262143,131071,65535,16380,896]],
        "6" => [21, [30720,524160,524224,524272,524272,495608,262652,252,254,126,126,65150,262143,524287,524287,1048575,2089471,2081023,2081023,2064639,2064510,2064638,2081022,2081022,1032444,1041404,524280,524272,131040,65472,3072]],
        "7" => [20, [0,1048575,1048575,1048575,1048575,1048575,1040384,516096,520192,258048,260096,260096,129024,130048,64512,65024,32256,32512,32512,16128,16256,8064,8128,8128,4032,4064,2016,2032,2032,1008,0]],
        "8" => [21, [7936,131040,262136,524284,1048574,1044990,1040638,1032318,1032318,1032318,1040638,516348,524284,131056,65504,262136,524284,1040638,1032318,2080895,2080895,2080895,2080895,2080895,1032318,1044990,1048574,524284,262136,65504,3584]],
        "9" => [21, [3840,32736,65528,131068,262140,520446,516222,1040511,1040511,1040447,1032255,2089023,2089087,2089087,2093311,2097150,2097150,2097148,2097144,1036256,1032192,1032192,1040384,516096,522244,261692,131068,65532,32764,16380,896]],
        ":" => [6, [0,0,0,0,0,0,0,0,63,63,63,63,63,63,63,63,0,0,0,0,0,0,63,63,63,63,63,63,63,63,0]],
        "." => [6, [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,63,63,63,63,63,63,63,63,0]],
        "-" => [11, [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2047,2047,2047,2047,2047,0,0,0,0,0,0,0,0,0,0]],
        "+" => [22, [0,0,0,0,0,7680,7680,7680,7680,7680,7680,7680,7680,7680,7680,4194303,4194303,4194303,4194303,4194303,7680,7680,7680,7680,7680,7680,7680,7680,7680,7680,0]],
        "," => [7, [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,126,126,126,126,126,126,126,63,63]]
    };

    function drawNumber(dc,x,y,msg,targetH,maxWidth,col) as Void {
        var n = msg.length();
        if (n == 0) { return; }
        var width = 0;
        for (var i = 0; i < n; i++) {
            var key = msg.substring(i,i+1);
            if (!numericGlyphs.hasKey(key)) {
                boxLabel(dc,x,y,msg,targetH,10,maxWidth,targetH+4,col,true,Graphics.FONT_SMALL,false);
                return;
            }
            width += numericGlyphs[key][0] + 2;
        }
        width -= 2;
        var scale = targetH / 31.0;
        if (width * scale > maxWidth) { scale = maxWidth / width.toFloat(); }
        // Keep the entire glyph rectangle inside the circular screen.
        var cx = dc.getWidth()/2.0; var cy = dc.getHeight()/2.0;
        var r = (cx < cy ? cx : cy)-3.0;
        while (scale > 0.25) {
            var dx = (x > cx ? x-cx : cx-x) + width*scale/2.0 + 1.0;
            var dy = (y > cy ? y-cy : cy-y) + 31*scale/2.0 + 1.0;
            if (dx*dx + dy*dy <= r*r) { break; }
            scale -= 0.025;
        }
        var left = x - width*scale/2.0;
        var top = y - 31*scale/2.0;
        var offset = 0;
        dc.setColor(col,Graphics.COLOR_TRANSPARENT);
        for (var k = 0; k < n; k++) {
            var glyph = numericGlyphs[msg.substring(k,k+1)];
            var gw = glyph[0]; var rows = glyph[1];
            for (var row = 0; row < 31; row++) {
                var y0 = (top+row*scale).toNumber();
                var y1 = (top+(row+1)*scale).toNumber();
                if (y1 <= y0) { continue; }
                var mask = rows[row]; var c = 0;
                while (c < gw) {
                    if ((mask & (1 << c)) == 0) { c++; continue; }
                    var first = c;
                    while (c < gw && (mask & (1 << c)) != 0) { c++; }
                    var x0 = (left+(offset+first)*scale).toNumber();
                    var x1 = (left+(offset+c)*scale).toNumber();
                    if (x1 > x0) { dc.fillRectangle(x0,y0,x1-x0,y1-y0); }
                }
            }
            offset += gw + 2;
        }
    }

    function ageText(age) as String {
        return age < 0 ? "--" : (age == 0 ? "<1m" : age.format("%d")+"m");
    }

    function isfColor(v) as Number {
        if (v == null) { return TITANIUM; }
        // The Trio watch payload carries ISF in mg/dL per unit, regardless of
        // the display preference. Same anchors as BGTP Home: 40/100/160.
        var raw = v.toFloat();
        return bgColor(raw <= 100 ? raw : 100 + (raw-100)*5);
    }

    function q(channel) as Number {
        return (Math.round(channel / 85.0) * 85.0).toNumber();
    }

    function ramp(val, stops, isInsulin) as Number {
        if (val == null) { return TITANIUM; }
        var x = val.toFloat();
        if (x < stops[0][0]) { x = stops[0][0]; }
        if (x > stops[stops.size()-1][0]) { x = stops[stops.size()-1][0]; }
        for (var i = 1; i < stops.size(); i++) {
            var a = stops[i-1];
            var b = stops[i];
            if (x <= b[0]) {
                var t = (x-a[0]) / (b[0]-a[0]).toFloat();
                var r = q(a[1] + t*(b[1]-a[1]));
                var g = q(a[2] + t*(b[2]-a[2]));
                var blue = q(a[3] + t*(b[3]-a[3]));
                // Preserve visible dark blues on reflective black, even at the high end.
                if (isInsulin && x >= 0 && r == 0 && g < 85) { r = 85; g = 85; }
                return (r << 16) | (g << 8) | blue;
            }
        }
        return TITANIUM;
    }

    function bgColor(v) as Number {
        return ramp(v, [[40,255,65,56],
            [54,255,85,48],
            [70,255,145,35],
            [80,225,205,35],
            [90,155,238,45],
            [100,0,255,0],
            [120,44,235,100],
            [140,28,220,160],
            [160,28,203,212],
            [180,40,175,250],
            [220,66,130,255],
            [260,88,102,246],
            [300,125,110,255],
            [350,120,96,240],
            [400,112,80,232]], false);
    }

    function iobColor(v) as Number {
        // Never make negative IOB blue, even with 64-color quantization.
        if (v != null && v < 0 && v > -0.1) { return 0xFFAAAA; }
        return ramp(v, [[-1.5,220,0,0],[-0.5,220,0,0],[-0.3,255,55,45],[-0.1,255,145,135],
            [0,181,233,255],[1,130,202,255],[2,66,181,255],[3,45,130,250],
            [4,34,101,245],[5,25,57,183],[7.3,25,42,165],[9.6,20,27,135]], true);
    }
    function tbrColor(v) as Number {
        return ramp(v, [[0,181,233,255],[1,66,181,255],[2,34,101,245],[3.5,25,57,183]], true);
    }

    function loopColor() as Number {
        var age = BoostData.loopAgeMin();
        if (age < 0) { return TITANIUM; }
        if (age <= 7) { return GREEN; }
        if (age <= 20) { return AMBER; }
        return RED;
    }

    function arrow(dc, x, y, dir, color) as Void {
        var a = 0.0;
        var dbl = false;
        if (dir == null) { label(dc,x,y,"-",12,10,16,color,true,Graphics.FONT_TINY); return; }
        if (dir.equals("DoubleUp")) { a = -90; dbl = true; }
        else if (dir.equals("SingleUp")) { a = -90; }
        else if (dir.equals("FortyFiveUp")) { a = -45; }
        else if (dir.equals("Flat")) { a = 0; }
        else if (dir.equals("FortyFiveDown")) { a = 45; }
        else if (dir.equals("SingleDown")) { a = 90; }
        else if (dir.equals("DoubleDown")) { a = 90; dbl = true; }
        else { label(dc,x,y,"-",12,10,16,color,true,Graphics.FONT_TINY); return; }
        if (dbl) {
            arrowOne(dc, x-5, y, a, 6, color);
            arrowOne(dc, x+5, y, a, 6, color);
        } else { arrowOne(dc, x, y, a, 9, color); }
    }

    function arrowOne(dc, x, y, deg, size, color) as Void {
        var a = deg * Math.PI / 180.0;
        var ca = Math.cos(a); var sa = Math.sin(a);
        var tx = x + size * ca; var ty = y + size * sa;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine((x-size*ca).toNumber(),(y-size*sa).toNumber(),tx.toNumber(),ty.toNumber());
        dc.drawLine(tx.toNumber(),ty.toNumber(),(tx+size*0.8*Math.cos(a+Math.PI-0.65)).toNumber(),
            (ty+size*0.8*Math.sin(a+Math.PI-0.65)).toNumber());
        dc.drawLine(tx.toNumber(),ty.toNumber(),(tx+size*0.8*Math.cos(a+Math.PI+0.65)).toNumber(),
            (ty+size*0.8*Math.sin(a+Math.PI+0.65)).toNumber());
        dc.setPenWidth(1);
    }

    function boostColor(phase) as Number {
        if (phase == null) { return TITANIUM; }
        // Same semantic differentiation as the iPhone: meal/watching/brakes amber,
        // observing/missing info titanium. No invented treatment status.
        if (phase.equals("No meal seen") || phase.equals("Observing")) { return CREAM; }
        return AMBER;
    }
    function doseColor(dose, tone) as Number {
        if (tone != null && tone.equals("limited")) { return AMBER; }
        if (tone != null && tone.equals("raised")) { return 0x55AAFF; }
        if (dose != null && dose.equals("No extra bolus")) { return CREAM; }
        return CREAM;
    }
    function value(v, fmt, unit) as String {
        if (v == null) { return "--"; }
        return (fmt.equals("%d") ? v.toNumber().format(fmt) : v.toFloat().format(fmt)) + unit;
    }
    function dateString() as String {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        return (info.day_of_week + " " + info.day.format("%d") + " " + info.month).toUpper();
    }
    function drawVitals(dc) as Void {
        var stats = System.getSystemStats();
        var ai = Activity.getActivityInfo();
        var hr = (ai != null) ? ai.currentHeartRate : null;
        var info = ActivityMonitor.getInfo();
        var steps = (info != null) ? info.steps : null;
        var ss = steps == null ? "--" : (steps >= 10000 ? (steps / 1000.0).format("%.1f") + "k" : steps.format("%d"));
        var hrColor = hr == null || hr <= 0 ? TITANIUM : HEART_CORAL;
        var stepsColor = steps == null ? TITANIUM : STEPS_MINT;

        // Both glyph and value use the exact activity identity (MIP-quantized)
        // from Trio's dark BlackGoldChrome; these are not clinical thresholds.
        dc.setColor(hrColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(65,219,4); dc.fillCircle(71,219,4);
        dc.fillPolygon([[61,220],[75,220],[68,230]]);
        boxLabel(dc,98,223,value(hr,"%d",""),23,12,43,20,hrColor,true,Graphics.FONT_TINY,false);

        rule(dc,130,216,130,231);
        dc.setColor(stepsColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(150,218,2); dc.fillRoundedRectangle(148,221,4,7,2);
        dc.fillCircle(158,215,2); dc.fillRoundedRectangle(156,218,4,7,2);
        boxLabel(dc,185,223,ss,23,12,47,20,stepsColor,true,Graphics.FONT_TINY,false);

        rule(dc,66,235,72,232); rule(dc,72,232,188,232); rule(dc,188,232,194,235);
        var batteryColor = stats.battery == null ? TITANIUM : (stats.battery <= 15 ? RED : (stats.battery <= 30 ? AMBER : CREAM));
        dc.setColor(batteryColor, Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(101,240,16,8); dc.fillRectangle(118,242,2,4);
        if (stats.battery != null) {
            var fill = (12 * stats.battery / 100.0).toNumber();
            if (fill > 0) { dc.fillRectangle(103,242,fill,4); }
        }
        boxLabel(dc,143,244,value(stats.battery,"%d","%"),19,10,43,15,batteryColor,true,Graphics.FONT_TINY,false);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var selected = Application.Properties.getValue("bgtpPrecisionFontColor");
        CREAM = selected == null ? GOLD : selected;
        dc.setColor(CREAM, BLACK); dc.clear();

        // Date above large gold clock; logo on the left as in the supplied face.
        var clock = System.getClockTime();
        boxLabel(dc,130,17,dateString(),15,10,112,15,CREAM,true,Graphics.FONT_TINY,false);
        boostMark(dc,55,47);
        drawNumber(dc,143,47,clock.hour.format("%02d")+":"+clock.min.format("%02d"),38,140,CREAM);
        rule(dc,30,70,43,70); rule(dc,43,70,49,74); rule(dc,49,74,211,74);
        rule(dc,211,74,217,70); rule(dc,217,70,230,70);

        // Glicemia and trend/delta share exactly the same Trio color ramp.
        // On this MIP screen the RGB channels are quantized to native levels.
        var age = BoostData.ageMin();
        var stale = age < 0 || age > 15;
        var bg = BoostData.bg();
        var glucoseCol = stale ? TITANIUM : bgColor(bg);
        drawNumber(dc,101,102,BoostData.bgText(),49,132,glucoseCol);
        arrow(dc,176,96,stale ? null : BoostData.dir(),glucoseCol);
        boxLabel(dc,176,117,BoostData.deltaText(),24,11,45,21,glucoseCol,true,Graphics.FONT_SMALL,false);
        rule(dc,199,83,199,127);
        ring(dc,222,101,15,loopColor());
        var loopAge = BoostData.loopAgeMin();
        boxLabel(dc,222,124,ageText(loopAge),15,9,38,16,loopColor(),true,Graphics.FONT_TINY,false);
        var units = BoostData.isMmol() ? "mmol/L" : "mg/dL";
        boxLabel(dc,112,135,units+"  CGM "+ageText(age),13,10,169,14,stale ? TITANIUM : CREAM,false,Graphics.FONT_TINY,false);

        // Boost messages occupy the full middle width; never truncate into
        // a misleading statement when a longer message cannot fit.
        var phase = Application.Storage.getValue("boostPhase");
        var dose = Application.Storage.getValue("boostDose");
        var meal = Application.Storage.getValue("boostMealState");
        var tone = Application.Storage.getValue("boostDoseTone");
        var boostDate = Application.Storage.getValue("boostDate");
        var nowMs = Time.now().value().toLong() * 1000;
        var boostStale = boostDate == null || boostDate > nowMs || (nowMs - boostDate) > 900000;
        if (boostStale) {
            boxLabel(dc,130,150,"Boost data unavailable",18,11,218,17,TITANIUM,true,Graphics.FONT_SMALL,true);
            boxLabel(dc,130,166,"See Trio",17,10,211,15,TITANIUM,false,Graphics.FONT_TINY,true);
        } else {
            var p = phase == null ? "" : phase;
            var d = dose == null ? "" : dose;
            if (p.equals("") && meal != null) { p = meal; }
            if (d.equals("") && meal != null && !p.equals(meal)) { d = meal; }
            boxLabel(dc,130,150,p,20,11,218,17,boostColor(p),true,Graphics.FONT_SMALL,true);
            boxLabel(dc,130,166,d,19,10,211,15,doseColor(d,tone),true,Graphics.FONT_SMALL,true);
        }
        rule(dc,23,176,237,176);

        // IOB / TBR / algorithm ISF in one aligned instrument row.
        var iob = BoostData.iob(); var tbr = BoostData.tbr(); var isf = BoostData.isf();
        var insulinStale = loopAge < 0 || loopAge > 20;
        var isfDisplay = isf;
        if (isf != null && BoostData.isMmol()) { isfDisplay = isf.toFloat() / 18.0; }
        boxLabel(dc,58,185,"IOB (U)",14,9,62,13,CREAM,true,Graphics.FONT_TINY,false);
        boxLabel(dc,130,185,"TBR (U/h)",14,9,70,13,CREAM,true,Graphics.FONT_TINY,false);
        boxLabel(dc,202,185,"ISF",14,9,62,13,CREAM,true,Graphics.FONT_TINY,false);
        drawNumber(dc,58,200,value(iob,"%.2f",""),19,66,insulinStale ? TITANIUM : iobColor(iob));
        drawNumber(dc,130,200,value(tbr,"%.2f",""),19,68,insulinStale ? TITANIUM : tbrColor(tbr));
        drawNumber(dc,202,200,value(isfDisplay,BoostData.isMmol() ? "%.1f" : "%d",""),19,62,insulinStale ? TITANIUM : isfColor(isf));
        rule(dc,94,179,94,209); rule(dc,166,179,166,209);
        rule(dc,43,211,217,211);

        drawVitals(dc);
    }

    function onEnterSleep() as Void { WatchUi.requestUpdate(); }
    function onExitSleep() as Void { WatchUi.requestUpdate(); }
}

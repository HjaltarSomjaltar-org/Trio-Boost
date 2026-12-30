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
    var CREAM = 0xFFFFAA; // user-selected neutral foreground
    const TITANIUM = 0xAAAAAA; // approximation of BGTP #C4B89D
    const GOLD = 0xFFAA55; // warmer native MIP bronze-gold rail
    const RIM_DARK = 0x555555; // subdued brushed titanium
    const RIM_BRONZE = 0xAA5500;
    const GREEN = 0x00FF00;
    const AMBER = 0xFFAA00;
    const RED = 0xFF5555;
    const BLACK = 0x000000;
    const HEART_CORAL = 0xFF5555;
    const STEPS_MINT = 0x00FFAA;
    const VC = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

    var emblemBitmap = null;

    function initialize() { WatchFace.initialize(); }
    function onLayout(dc as Graphics.Dc) as Void {
        emblemBitmap = WatchUi.loadResource(Rez.Drawables.BgtpEmblem);
    }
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
        // Keep measured text off adjacent rails and rows even when the device
        // selects a different vector font or a long value.
        var maxHeight = 260;
        if (y == 14) { maxHeight = 12; }
        else if (y == 39) { maxHeight = 38; }
        else if (y == 89) { maxHeight = 50; }
        else if (y == 120) { maxHeight = 12; }
        else if (y == 133) { maxHeight = 14; }
        else if (y == 147) { maxHeight = 14; }
        else if (y == 165) { maxHeight = 12; }
        else if (y == 182) { maxHeight = 24; }
        else if (y == 209) { maxHeight = 24; }
        else if (y == 237) { maxHeight = 20; }
        return dims[0] <= maxWidth && dims[1] <= maxHeight && dx * dx + dy * dy <= r * r;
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
        // Filled outer/inner circles guarantee a consistent thick hollow 7 px stroke.
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r);
        dc.setColor(BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r - 7);
    }

    // Machined BGTP screw heads: three native MIP shades and a diagonal slot.
    // Four 9-pixel fasteners frame the central section, within the safe circle.
    function fastener(dc, x, y) as Void {
        dc.setPenWidth(1);
        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 4);
        dc.setColor(0xAA5500, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 3);
        dc.setColor(0xFFFFAA, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x - 2, y - 2, x, y - 3);
        dc.drawLine(x - 3, y - 1, x - 3, y);
        dc.setColor(BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x - 2, y + 2, x + 2, y - 2);
    }

    // A slim brushed-metal annulus, outside all existing readouts. Native
    // 1-pixel hairlines instead of a full-screen texture preserve contrast.
    function precisionRim(dc) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        dc.setPenWidth(1);
        dc.setColor(RIM_DARK, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, 128);
        dc.drawCircle(cx, cy, 123);
        // Horizontal machining strokes confined to the narrow perimeter.
        for (var dy = -120; dy <= 120; dy += 4) {
            var inner = Math.sqrt(124.0 * 124.0 - dy * dy).toNumber();
            var outer = Math.sqrt(127.0 * 127.0 - dy * dy).toNumber();
            dc.drawLine(cx - outer, cy + dy, cx - inner, cy + dy);
            dc.drawLine(cx + inner, cy + dy, cx + outer, cy + dy);
        }
        dc.setColor(RIM_BRONZE, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, 126);
        // Sixteen 5px screw heads. The perimeter is separate from the
        // four existing central-separator fasteners.
        for (var i = 0; i < 16; i++) {
            var angle = i * Math.PI / 8.0;
            var x = cx + Math.round(126.0 * Math.cos(angle)).toNumber();
            var y = cy + Math.round(126.0 * Math.sin(angle)).toNumber();
            dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y, 2);
            dc.setColor(0xFFFFAA, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x - 1, y - 1, 1, 1);
            dc.setColor(BLACK, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(x - 1, y + 1, x + 1, y - 1);
        }
    }

    function separator(dc, y, inverse) as Void {
        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        if (inverse) {
            dc.drawLine(16, y - 7, 29, y - 3);
            dc.drawLine(29, y - 3, 36, y);
            dc.drawLine(36, y, 224, y);
            dc.drawLine(224, y, 231, y - 3);
            dc.drawLine(231, y - 3, 244, y - 7);
            dc.setPenWidth(1);
            dc.setColor(0xFFFFAA, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(37, y - 1, 223, y - 1);
            fastener(dc, 16, y - 7);
            fastener(dc, 244, y - 7);
        } else {
            dc.drawLine(25, y + 4, 34, y + 4);
            dc.drawLine(34, y + 4, 40, y);
            dc.drawLine(40, y, 220, y);
            dc.drawLine(220, y, 226, y + 4);
            dc.drawLine(226, y + 4, 235, y + 4);
            dc.setPenWidth(1);
            dc.setColor(0xFFFFAA, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(41, y - 1, 219, y - 1);
            fastener(dc, 25, y + 4);
            fastener(dc, 235, y + 4);
        }
    }

    // Real Trio Boost app icon, reduced from the original artwork to 30x30
    // native MIP pixels. All four bitmap corners are inside the active circle.
    function emblem(dc, x, y) as Void {
        if (emblemBitmap != null) {
            dc.drawBitmap(x - 15, y - 15, emblemBitmap);
        }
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

    // Native MIP stops, selected for contrast on reflective black. The dynamic
    // direction stays the same as Trio: red below, pure green at 100, cyan/blue above.
    function bgColor(v) as Number {
        return ramp(v, [[40,255,0,0],
            [54,255,85,0],
            [70,255,170,0],
            [80,255,255,0],
            [90,85,255,0],
            [100,0,255,0],
            [120,0,255,85],
            [140,0,255,170],
            [160,0,255,255],
            [180,0,170,255],
            [220,0,85,255],
            [260,85,85,255],
            [300,170,85,255],
            [350,170,0,255],
            [400,170,0,255]], false);
    }

    function iobColor(v) as Number {
        // Keep negative IOB visibly red; avoid low-contrast navy at high IOB.
        if (v != null && v < 0 && v > -0.1) { return 0xFF5555; }
        return ramp(v, [[-1.5,255,0,0],[-0.5,255,0,0],[-0.3,255,85,0],[-0.1,255,85,85],
            [0,85,255,255],[1,0,255,255],[2,0,170,255],[3,0,170,255],
            [4,0,85,255],[5,85,85,255],[7.3,85,85,255],[9.6,85,85,170]], true);
    }
    function tbrColor(v) as Number {
        return ramp(v, [[0,85,255,255],[1,0,170,255],[2,0,85,255],[3.5,85,85,255]], true);
    }

    // The phone sends the scheduled Therapy reference in raw mg/dL/U.
    // The existing ISF readout remains the loop's calculated value, in user units.
    // Without a valid reference, use neutral titanium rather than guessing 100.
    function isfColor(v) as Number {
        var reference = Application.Storage.getValue("therapyISF");
        if (v == null || v <= 0 || reference == null || reference <= 0) { return TITANIUM; }
        var raw = v.toFloat() * (BoostData.isMmol() ? 18.0 : 1.0);
        var difference = raw - reference.toFloat();
        return bgColor(100 + (difference <= 0 ? difference : difference * 5));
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
        if (phase.equals("No meal seen") || phase.equals("Observing") || phase.equals("Watching a rise")) { return CREAM; }
        return AMBER;
    }
    function doseColor(dose, tone) as Number {
        if (tone != null && tone.equals("limited")) { return AMBER; }
        if (tone != null && tone.equals("raised")) { return 0x00AAFF; }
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
    function drawBattery(dc) as Void {
        var stats = System.getSystemStats();
        var batteryColor = stats.battery == null ? TITANIUM : (stats.battery <= 15 ? RED : (stats.battery <= 30 ? AMBER : CREAM));
        // Center the complete battery group in its own row, below the vitals.
        dc.setPenWidth(1);
        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(76,227,84,224);
        dc.drawLine(84,224,176,224);
        dc.drawLine(176,224,184,227);
        dc.setColor(0xFFFFAA, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(85,225,175,225);
        dc.setColor(batteryColor, Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(99,232,18,10);
        dc.fillRectangle(117,235,2,4);
        if (stats.battery != null) {
            var fill = (13 * stats.battery / 100.0).toNumber();
            if (fill > 0) { dc.fillRectangle(101,234,fill,6); }
        }
        label(dc,140,237,value(stats.battery,"%d","%"),17,11,39,batteryColor,true,Graphics.FONT_TINY);
    }

    // Distinct forefoot, heel and two toe accents at native pixel resolution.
    // A narrow heel gap gives the silhouette a readable shoe-print shape.
    function footprint(dc, x, y, mirror) as Void {
        var m = mirror ? -1 : 1;
        dc.fillPolygon([
            [x-3*m,y-6],[x+2*m,y-7],[x+4*m,y-5],
            [x+4*m,y-1],[x+2*m,y+2],[x-3*m,y+2],
            [x-4*m,y-1],[x-4*m,y-4]
        ]);
        dc.fillCircle(x-1*m,y+6,3);
        dc.fillCircle(x+2*m,y-10,1);
        dc.fillCircle(x-1*m,y-10,1);
    }

    function drawVitals(dc) as Void {
        var ai = Activity.getActivityInfo();
        var hr = (ai != null) ? ai.currentHeartRate : null;
        var info = ActivityMonitor.getInfo();
        var steps = (info != null) ? info.steps : null;
        var ss = steps == null ? "--" : (steps >= 10000 ? (steps / 1000.0).format("%.1f") + "k" : steps.format("%d"));

        var hrColor = hr == null || hr <= 0 ? TITANIUM : HEART_CORAL;
        var stepsColor = steps == null ? TITANIUM : STEPS_MINT;

        // Dedicated row: neither footprint touches a divider or the step count.
        dc.setPenWidth(1);
        dc.setColor(hrColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(50,205,6);
        dc.fillCircle(60,205,6);
        dc.fillPolygon([[44,206],[66,206],[55,220]]);
        label(dc,94,209,hr == null || hr <= 0 ? "--" : value(hr,"%d",""),27,12,50,hrColor,true,Graphics.FONT_TINY);

        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(130,199,130,222);

        dc.setColor(stepsColor, Graphics.COLOR_TRANSPARENT);
        footprint(dc,144,212,true);
        footprint(dc,157,208,false);
        label(dc,190,209,ss,27,12,49,stepsColor,true,Graphics.FONT_TINY);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var selected = Application.Properties.getValue("bgtpFontColor");
        CREAM = selected == null ? 0xFFFFAA : selected;
        dc.setColor(CREAM, BLACK); dc.clear();
        precisionRim(dc);
        // Keep the entire face visible at rest on MIP; no AMOLED-style AOD layout.
        var clock = System.getClockTime();
        label(dc,130,14,dateString(),13,10,104,CREAM,true,Graphics.FONT_SMALL);
        emblem(dc,72,43);
        label(dc,145,39,clock.hour.format("%02d")+":"+clock.min.format("%02d"),43,29,110,CREAM,true,Graphics.FONT_NUMBER_MEDIUM);
        separator(dc,60,false);

        var age = BoostData.ageMin();
        var stale = age < 0 || age > 15;
        var bg = BoostData.bg();
        var glucoseCol = stale ? TITANIUM : bgColor(bg);
        label(dc,82,89,BoostData.bgText(),61,36,114,glucoseCol,true,Graphics.FONT_NUMBER_HOT);
        arrow(dc,151,89,stale ? null : BoostData.dir(),glucoseCol);
        label(dc,183,89,BoostData.deltaText(),23,13,39,glucoseCol,true,Graphics.FONT_SMALL);
        label(dc,183,113,age < 0 ? "--" : (age == 0 ? "<1m" : age.format("%d")+"m"),14,10,39,stale ? TITANIUM : CREAM,true,Graphics.FONT_SMALL);
        label(dc,82,120,BoostData.isMmol() ? "mmol/L" : "mg/dL",12,10,78,CREAM,false,Graphics.FONT_TINY);
        // Loop retains its freshness semantics; separate from CGM reading age.
        ring(dc,225,98,16,loopColor());

        var phase = Application.Storage.getValue("boostPhase");
        var dose = Application.Storage.getValue("boostDose");
        var meal = Application.Storage.getValue("boostMealState");
        var tone = Application.Storage.getValue("boostDoseTone");
        var boostDate = Application.Storage.getValue("boostDate");
        var nowMs = Time.now().value().toLong() * 1000;
        var boostStale = boostDate == null || boostDate > nowMs || (nowMs - boostDate) > 900000;
        if (boostStale) {
            label(dc,130,133,"Boost data unavailable",15,11,205,TITANIUM,true,Graphics.FONT_SMALL);
            label(dc,130,147,"See Trio",13,10,211,TITANIUM,false,Graphics.FONT_TINY);
        } else {
            // Prefer actual phase and dose; retain meal-state text when it fits as a third field.
            var p = phase == null ? "" : phase;
            var d = dose == null ? "" : dose;
            if (p.equals("") && meal != null) { p = meal; }
            if (d.equals("") && meal != null && !p.equals(meal)) { d = meal; }
            label(dc,130,133,p,16,11,224,boostColor(p),true,Graphics.FONT_SMALL);
            label(dc,130,147,d,14,10,224,doseColor(d,tone),true,Graphics.FONT_SMALL);
        }
        separator(dc,157,true);

        var iob = BoostData.iob(); var tbr = BoostData.tbr(); var isf = BoostData.isf();
        var loopAge = BoostData.loopAgeMin();
        var insulinStale = loopAge < 0 || loopAge > 20;
        label(dc,62,165,"IOB (U)",11,10,61,CREAM,true,Graphics.FONT_TINY);
        label(dc,130,165,"TBR (U/h)",11,10,61,CREAM,true,Graphics.FONT_TINY);
        label(dc,198,165,"ISF",11,10,61,CREAM,true,Graphics.FONT_TINY);
        label(dc,62,182,value(iob,"%.2f",""),28,13,64,insulinStale ? TITANIUM : iobColor(iob),true,Graphics.FONT_SMALL);
        label(dc,130,182,value(tbr,"%.2f",""),28,13,64,insulinStale ? TITANIUM : tbrColor(tbr),true,Graphics.FONT_SMALL);
        label(dc,198,182,value(isf,BoostData.isMmol() ? "%.1f" : "%d",""),28,13,64,insulinStale ? TITANIUM : isfColor(isf),true,Graphics.FONT_SMALL);

        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(96,161,96,192);
        dc.drawLine(164,161,164,192);
        dc.drawLine(36,195,224,195);
        dc.setColor(0xFFFFAA, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(37,194,223,194);
        drawVitals(dc);
        drawBattery(dc);
    }

    function onEnterSleep() as Void { WatchUi.requestUpdate(); }
    function onExitSleep() as Void { WatchUi.requestUpdate(); }
}

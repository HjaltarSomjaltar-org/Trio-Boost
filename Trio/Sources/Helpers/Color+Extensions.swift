import SwiftUI
import UIKit

extension Color {
    static let carbs = Color(red: 1.0, green: 0.761, blue: 0.302)

    static let fresh = Color("fresh")

    static let glucose = Color("glucose")

    static let insulin = Color(red: 0.216, green: 0.812, blue: 1.0)

    // The loopAccent color is intended to be use as the app accent color.
    public static let loopAccent = Color("accent")

    public static let warning = Color("warning")
}

// Color version of the UIColor context colors
public extension Color {
    static let agingColor = warning

    static let axisLabelColor = secondary

    static let axisLineColor = clear

    #if os(iOS)
        static let cellBackgroundColor = Color(UIColor.cellBackgroundColor)
        static let gridColor = Color(UIColor.gridColor)
        static let unknownColor = Color(UIColor.unknownColor)
    #endif

    static let carbTintColor = carbs

    static let critical = red

    static let destructive = critical

    static let glucoseTintColor = glucose

    static let invalid = critical

    static let insulinTintColor = insulin

    static let pumpStatusNormal = insulin

    static let staleColor = critical
}

extension Color {
    static let loopGray = Color("LoopGray")
    static let loopGreen = Color("LoopGreen")
    static let loopYellow = Color("LoopYellow")
    static let loopRed = Color("LoopRed")
    static let loopManualTemp = Color("ManualTempBasal")
    static let bgDarkBlue = Color("Background_DarkBlue")
    static let bgDarkerDarkBlue = Color("Background_DarkerDarkBlue")
    static let chart = Color("Chart")
    static let tabBar = Color("TabBar")
    //   static let insulin = Color("Insulin")
    static let uam = Color(red: 1.0, green: 0.2, blue: 0.6)
    static let zt = Color(red: 0.831, green: 1.0, blue: 0.0)
    static let tempBasal = Color("TempBasal")
    static let basal = Color("Basal")
    static let darkerBlue = Color("DarkerBlue")
    static let minus = Color("minus")
    static let darkGray = Color("darkGray")
    static let darkGreen = Color("darkGreen")
    static let darkOrange = Color("darkOrange")
}

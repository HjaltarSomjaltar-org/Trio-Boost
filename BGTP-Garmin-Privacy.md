# BGTP Trio Boost — Privacy notice (private beta)

Last updated: 27 December 2026  
App ID: 1345ae6f-5483-4607-a16e-a6176f40a0a9

This notice covers the Black Gold Titanium Precision watch face for Garmin fēnix 7, built in Trio mode and intended for the developer's personal beta testing with the paired Trio iPhone application.

## Data used and purposes

- The watch face uses the watch's time, date and battery level to display them.
- Trio sends glucose readings, trend, change, timestamps, insulin-on-board, temporary basal rate, insulin sensitivity, loop timing, glucose units, Boost status and dose-related fields, and any carbohydrates-on-board value included in the existing payload (not displayed in this design). These fields are processed to show the current information and indicate when it is stale.
- The watch reads heart rate and cumulative steps from its activity monitoring APIs. It displays activity information and sends recent timestamped heart-rate samples (up to 20 samples from the preceding ten minutes) and a timestamped cumulative step count back to the paired Trio app. This retains the existing BoostGarmin activity-sharing integration.

Glucose, insulin and activity information can be sensitive health-related personal data. Use the private beta only with your own paired devices and account.

## Transfer, storage and access

The Trio-mode watch face exchanges data with the paired iPhone through Garmin Connect IQ phone messaging. It retains the latest received status and measurement values in the watch application's local storage so it can display them between updates, including when a fresh reading is temporarily unavailable. The watch face itself has no developer-operated collection server, advertising, or analytics service. The exchange of health and activity data is for the watch face display and the existing Trio integration, not for advertising or sale.

Garmin Connect, the operating systems and Trio are separate components with their own permissions, settings, retention, sync and privacy practices. This notice does not claim that those components never store, upload or otherwise process the data. Any additional services configured in Trio are outside the scope of this watch face.

## Your choices

You can stop future watch face communication by removing the BGTP watch face from your Garmin device or disabling its integration in Trio. Use your Garmin and Trio settings to manage applicable permissions and the data already held by each component. Removing the watch face does not necessarily remove information already received or recorded elsewhere.

For privacy questions or requests, use the developer contact provided through the Garmin Connect IQ listing, if available, or contact the maintainer through the [project repository](https://github.com/HjaltarSomjaltar-org/Trio-Boost). Do not post personal or medical data in public issues.

## Testing and limitations

This private beta is a secondary information display and activity-data bridge, not a medical dosing interface. Displayed values can be delayed, missing or inaccurate. Confirm values and alerts using the primary glucose monitoring and insulin delivery system. Do not rely on the watch face for treatment decisions or safety-critical alerts.

This notice applies only to the described private beta, not other BoostGarmin builds or public releases.

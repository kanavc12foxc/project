# Local AI Fitness App

A local-first, offline iOS fitness app (SwiftUI + `FitnessCore` Swift package). Health and workout data stay encrypted on the device with zero network calls or analytics.

## Run on your iPhone (Xcode)
1. Clone this repository and open `FitnessApp.xcodeproj` in Xcode (iOS 17.6+ target).
2. Select the **FitnessApp** target → **Signing & Capabilities**.
3. Pick your own **Team** (free or paid Apple ID works) and change **Bundle Identifier** from `com.local.FitnessApp` to a unique reverse-DNS ID (e.g. `com.yourname.FitnessApp`).
4. Connect your iPhone (enable **Developer Mode** on iOS if prompted), select it as the run destination, and press **Run (`⌘R`)**.
5. To run all checks locally:
   ```bash
   ./scripts/check.sh
   ```

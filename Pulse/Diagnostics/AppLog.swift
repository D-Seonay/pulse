import os
import PulseDomain

/// The app log (category « app »), under the app's subsystem. Caught errors are noted there with `failure` or `attempt`; no health
/// value goes in.
let logger = PulseLog.logger("app")

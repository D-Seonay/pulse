import os
import PulseDomain

/// The log of the PulseServices module (category « services »), under the app's subsystem. Caught errors are noted there
/// with `failure` or `attempt`; no health value goes in.
let logger = PulseLog.logger("services")

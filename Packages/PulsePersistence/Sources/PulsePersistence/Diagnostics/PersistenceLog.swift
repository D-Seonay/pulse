import os
import PulseDomain

/// The log of the PulsePersistence module (category « persistence »), under the app subsystem. Caught errors are noted there
/// with `failure` or `attempt`; no health value enters it.
let logger = PulseLog.logger("persistence")

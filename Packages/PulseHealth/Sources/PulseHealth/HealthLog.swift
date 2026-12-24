import os
import PulseDomain

/// The PulseHealth module log (« health » category), under the app subsystem. Caught errors
/// are recorded there with `failure` or `attempt`; no health value goes in.
let logger = PulseLog.logger("health")

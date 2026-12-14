import Foundation

/// Ce que le suivi de la localisation livre : un point, ou ce que le système dit quand il n'en donne pas (issue #206).
public enum RunLocationEvent: Sendable, Equatable {
    case point(RunTrackPoint)
    /// L'appareil ne bouge pas : le système suspend ses points (feu rouge, pause debout, tapis de course). Le signal n'est pas
    /// perdu, les points reprennent au premier déplacement.
    case stationary
    /// Le système ne peut pas donner de position : hors de portée, autorisation retirée ou restreinte.
    case unavailable
}

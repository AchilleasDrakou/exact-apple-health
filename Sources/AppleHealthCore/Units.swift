import Foundation
import HealthKit

enum AHFamily: Sendable {
  case count, length, mass, energy, time, rate, share, temperature, pressure
  case glucose, insulin, volume, flow, oxygen, sound, power, speed
}

/// Every unit word the API takes. HealthKit raises an exception Swift cannot catch for a malformed or
/// unsuitable unit, so units come only from this list and never from text.
enum AHUnit: String, Sendable, CaseIterable {
  case count
  case meter = "m"
  case kilometer = "km"
  case centimeter = "cm"
  case inch = "in"
  case foot = "ft"
  case mile = "mi"
  case kilogram = "kg"
  case gram = "g"
  case milligram = "mg"
  case microgram = "mcg"
  case pound = "lb"
  case ounce = "oz"
  case stone = "st"
  case kilocalorie = "kcal"
  case kilojoule = "kJ"
  case joule = "J"
  case minute = "min"
  case second = "s"
  case millisecond = "ms"
  case hour = "hr"
  case perMinute = "count/min"
  case perSecond = "count/s"
  case percent
  case fraction
  case celsius = "degC"
  case fahrenheit = "degF"
  case millimeterOfMercury = "mmHg"
  case kilopascal = "kPa"
  case milligramPerDeciliter = "mg/dL"
  case millimolePerLiter = "mmol/L"
  case internationalUnit = "IU"
  case milliliter = "mL"
  case liter = "L"
  case fluidOunce = "fl_oz_us"
  case literPerMinute = "L/min"
  case milliliterPerKilogramMinute = "ml/(kg*min)"
  case decibel = "dBASPL"
  case watt = "W"
  case meterPerSecond = "m/s"
  case kilometerPerHour = "km/hr"
  case milePerHour = "mi/hr"

  /// The unit named by `word`, or the type's own unit when `word` is nil.
  static func pick(_ word: String?, for type: AHType) throws -> AHUnit? {
    guard let word else { return type.unit }
    guard let unit = AHUnit(rawValue: word) else { throw AHFailure(.invalid, "unknown unit") }
    guard let own = type.unit else {
      throw AHFailure(.invalid, "\(type.word) does not take a unit")
    }
    guard unit.family == own.family else {
      let words = allCases.filter { $0.family == own.family }.map(\.rawValue)
      throw AHFailure(
        .invalid, "\(word) does not fit \(type.word), use one of \(words.joined(separator: ", "))")
    }
    return unit
  }

  /// HealthKit's percent runs from 0 to 1. A value read in `hk` is multiplied by this, a value to save
  /// is divided by it.
  var scale: Double { self == .percent ? 100 : 1 }

  var family: AHFamily {
    switch self {
    case .count: .count
    case .meter, .kilometer, .centimeter, .inch, .foot, .mile: .length
    case .kilogram, .gram, .milligram, .microgram, .pound, .ounce, .stone: .mass
    case .kilocalorie, .kilojoule, .joule: .energy
    case .minute, .second, .millisecond, .hour: .time
    case .perMinute, .perSecond: .rate
    case .percent, .fraction: .share
    case .celsius, .fahrenheit: .temperature
    case .millimeterOfMercury, .kilopascal: .pressure
    case .milligramPerDeciliter, .millimolePerLiter: .glucose
    case .internationalUnit: .insulin
    case .milliliter, .liter, .fluidOunce: .volume
    case .literPerMinute: .flow
    case .milliliterPerKilogramMinute: .oxygen
    case .decibel: .sound
    case .watt: .power
    case .meterPerSecond, .kilometerPerHour, .milePerHour: .speed
    }
  }

  var hk: HKUnit {
    switch self {
    case .count: return HKUnit.count()
    case .meter: return HKUnit.meter()
    case .kilometer: return HKUnit.meterUnit(with: .kilo)
    case .centimeter: return HKUnit.meterUnit(with: .centi)
    case .inch: return HKUnit.inch()
    case .foot: return HKUnit.foot()
    case .mile: return HKUnit.mile()
    case .kilogram: return HKUnit.gramUnit(with: .kilo)
    case .gram: return HKUnit.gram()
    case .milligram: return HKUnit.gramUnit(with: .milli)
    case .microgram: return HKUnit.gramUnit(with: .micro)
    case .pound: return HKUnit.pound()
    case .ounce: return HKUnit.ounce()
    case .stone: return HKUnit.stone()
    case .kilocalorie: return HKUnit.kilocalorie()
    case .kilojoule: return HKUnit.jouleUnit(with: .kilo)
    case .joule: return HKUnit.joule()
    case .minute: return HKUnit.minute()
    case .second: return HKUnit.second()
    case .millisecond: return HKUnit.secondUnit(with: .milli)
    case .hour: return HKUnit.hour()
    case .perMinute: return HKUnit.count().unitDivided(by: HKUnit.minute())
    case .perSecond: return HKUnit.count().unitDivided(by: HKUnit.second())
    case .percent, .fraction: return HKUnit.percent()
    case .celsius: return HKUnit.degreeCelsius()
    case .fahrenheit: return HKUnit.degreeFahrenheit()
    case .millimeterOfMercury: return HKUnit.millimeterOfMercury()
    case .kilopascal: return HKUnit.pascalUnit(with: .kilo)
    case .milligramPerDeciliter:
      return HKUnit.gramUnit(with: .milli).unitDivided(by: HKUnit.literUnit(with: .deci))
    case .millimolePerLiter:
      return HKUnit.moleUnit(with: .milli, molarMass: HKUnitMolarMassBloodGlucose)
        .unitDivided(by: HKUnit.liter())
    case .internationalUnit: return HKUnit.internationalUnit()
    case .milliliter: return HKUnit.literUnit(with: .milli)
    case .liter: return HKUnit.liter()
    case .fluidOunce: return HKUnit.fluidOunceUS()
    case .literPerMinute: return HKUnit.liter().unitDivided(by: HKUnit.minute())
    case .milliliterPerKilogramMinute:
      return HKUnit.literUnit(with: .milli)
        .unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: HKUnit.minute()))
    case .decibel: return HKUnit.decibelAWeightedSoundPressureLevel()
    case .watt: return HKUnit.watt()
    case .meterPerSecond: return HKUnit.meter().unitDivided(by: HKUnit.second())
    case .kilometerPerHour: return HKUnit.meterUnit(with: .kilo).unitDivided(by: HKUnit.hour())
    case .milePerHour: return HKUnit.mile().unitDivided(by: HKUnit.hour())
    }
  }
}

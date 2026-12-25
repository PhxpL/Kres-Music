import Foundation

/// Who the pet is. They are drawn in code, so a new one is a few colours and a pair of ears.
public enum PetSkin: String, CaseIterable, Identifiable, Sendable {
    case cream, midnight, bunny, bear, ghost, robot

    public var id: String { rawValue }

    enum Ears { case cat, bunny, bear, none, antenna }

    var ears: Ears {
        switch self {
        case .cream, .midnight: .cat
        case .bunny: .bunny
        case .bear: .bear
        case .ghost: .none
        case .robot: .antenna
        }
    }

    /// As 0xRRGGBB.
    var fur: UInt32 {
        switch self {
        case .cream: 0xFBE3C0
        case .midnight: 0x3A3F5C
        case .bunny: 0xF7EDF2
        case .bear: 0xB98760
        case .ghost: 0xEDF3FF
        case .robot: 0xBFC9D6
        }
    }

    var shade: UInt32 {
        switch self {
        case .cream: 0xE9B27A
        case .midnight: 0x2A2E47
        case .bunny: 0xE2C7D4
        case .bear: 0x8F6341
        case .ghost: 0xC9D6F2
        case .robot: 0x8E9BAD
        }
    }

    var belly: UInt32 {
        switch self {
        case .cream: 0xFFF6E8
        case .midnight: 0x59608A
        case .bunny: 0xFFFFFF
        case .bear: 0xE3BF9A
        case .ghost: 0xFFFFFF
        case .robot: 0xDDE4EC
        }
    }

    var ink: UInt32 { self == .midnight ? 0xFFF1B8 : 0x35263A }
}

/// One filled or drawn shape. The pet stands on y = 1, x goes from 0 to 1 and y down from 0.
public struct PetShape: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case move(Double, Double), line(Double, Double)
        case quad(Double, Double, control: (Double, Double))
        case ellipse(x: Double, y: Double, width: Double, height: Double)
        case box(x: Double, y: Double, width: Double, height: Double, radius: Double)
        case close

        public static func == (a: Step, b: Step) -> Bool { "\(a)" == "\(b)" }
    }

    public enum Paint: Equatable, Sendable {
        case color(UInt32)
        /// The colour of the song.
        case accent
    }

    public let steps: [Step]
    public let paint: Paint
    /// Filled when nil.
    public var line: Double?
    public var opacity = 1.0
}

public enum PetDrawing {
    /// Everything back to front, before the pose moves the whole of it.
    public static func shapes(_ skin: PetSkin, pose: PetPose) -> [PetShape] {
        var shapes: [PetShape] = []
        func fill(_ color: UInt32, _ steps: PetShape.Step..., opacity: Double = 1) {
            shapes.append(PetShape(steps: steps, paint: .color(color), opacity: opacity))
        }
        func stroke(_ paint: PetShape.Paint, _ line: Double, _ steps: PetShape.Step...) {
            shapes.append(PetShape(steps: steps, paint: paint, line: line))
        }
        func ellipse(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> PetShape.Step {
            .ellipse(x: x - width / 2, y: y - height / 2, width: width, height: height)
        }

        let swing = pose.step.map { sin($0 * 2 * .pi) * 0.035 } ?? 0
        let isRobot = skin == .robot, isGhost = skin == .ghost

        // The tail.
        switch skin.ears {
        case .cat:
            stroke(.color(skin.shade), 0.065, .move(0.74, 0.90), .quad(0.90, 0.68 + swing, control: (0.95, 0.92)))
        case .bunny:
            fill(skin.belly, ellipse(0.77, 0.86, 0.13, 0.13))
        case .bear:
            fill(skin.shade, ellipse(0.76, 0.87, 0.09, 0.09))
        case .none, .antenna:
            break
        }

        // The ears.
        switch skin.ears {
        case .cat:
            for side in [-1.0, 1.0] {
                let x = 0.5 + side * 0.20
                fill(skin.fur, .move(x - 0.115, 0.36), .quad(x + side * 0.055, 0.115, control: (x - 0.05 + side * 0.03, 0.17)),
                     .quad(x + 0.115, 0.36, control: (x + 0.07 + side * 0.03, 0.17)), .close)
                fill(0xF29A9A, .move(x - 0.055, 0.32), .quad(x + side * 0.042, 0.175, control: (x - 0.02 + side * 0.02, 0.21)),
                     .quad(x + 0.06, 0.32, control: (x + 0.04 + side * 0.02, 0.21)), .close, opacity: 0.8)
            }
        case .bunny:
            for side in [-1.0, 1.0] {
                fill(skin.fur, ellipse(0.5 + side * 0.13, 0.185, 0.13, 0.34))
                fill(0xF4AFC2, ellipse(0.5 + side * 0.13, 0.19, 0.062, 0.24), opacity: 0.8)
            }
        case .bear:
            for side in [-1.0, 1.0] {
                fill(skin.fur, ellipse(0.5 + side * 0.22, 0.24, 0.17, 0.17))
                fill(skin.belly, ellipse(0.5 + side * 0.22, 0.245, 0.09, 0.09))
            }
        case .antenna:
            stroke(.color(skin.shade), 0.026, .move(0.5, 0.26), .line(0.5, 0.13))
            shapes.append(PetShape(steps: [ellipse(0.5, 0.105, 0.08, 0.08)], paint: .accent))
        case .none:
            break
        }

        // The body, with feet that step.
        if isGhost {
            fill(skin.fur, .move(0.24, 0.55), .line(0.76, 0.55), .line(0.80, 0.93), .quad(0.68, 0.93, control: (0.74, 1.01 - swing)),
                 .quad(0.56, 0.93, control: (0.62, 0.86)), .quad(0.44, 0.93, control: (0.50, 1.01 + swing)),
                 .quad(0.32, 0.93, control: (0.38, 0.86)), .quad(0.20, 0.93, control: (0.26, 1.01 - swing)), .close)
        } else {
            fill(skin.shade, ellipse(0.39, 0.965 - max(swing, 0), 0.17, 0.075))
            fill(skin.shade, ellipse(0.61, 0.965 - max(-swing, 0), 0.17, 0.075))
            fill(skin.fur, .box(x: 0.27, y: 0.58, width: 0.46, height: 0.385, radius: isRobot ? 0.09 : 0.19))
            fill(skin.belly, ellipse(0.5, 0.84, 0.27, 0.22))
        }

        // The head.
        if isRobot {
            fill(skin.fur, .box(x: 0.17, y: 0.24, width: 0.66, height: 0.47, radius: 0.13))
            fill(0x26303D, .box(x: 0.24, y: 0.33, width: 0.52, height: 0.29, radius: 0.09))
        } else {
            fill(skin.fur, ellipse(0.5, 0.47, isGhost ? 0.60 : 0.70, isGhost ? 0.60 : 0.50))
        }
        if skin == .cream {
            // Three stripes on the forehead.
            for (x, length) in [(-0.055, 0.055), (0.0, 0.08), (0.055, 0.055)] {
                stroke(.color(skin.shade), 0.022, .move(0.5 + x, 0.245), .line(0.5 + x * 0.9, 0.245 + length))
            }
        }

        // The face.
        let ink = isRobot ? PetShape.Paint.accent : .color(skin.ink)
        let eyeY = 0.485
        for side in [-1.0, 1.0] {
            let x = 0.5 + side * 0.145
            if pose.isSmiling {
                stroke(ink, 0.026, .move(x - 0.045, eyeY + 0.015), .quad(x + 0.045, eyeY + 0.015, control: (x, eyeY - 0.06)))
            } else if pose.eyes < 0.25 {
                stroke(ink, 0.022, .move(x - 0.045, eyeY + 0.005), .quad(x + 0.045, eyeY + 0.005, control: (x, eyeY + 0.045)))
            } else {
                shapes.append(PetShape(steps: [ellipse(x, eyeY, 0.075, 0.10 * pose.eyes)], paint: ink))
                if !isRobot, pose.eyes > 0.7 { fill(0xFFFFFF, ellipse(x + 0.014, eyeY - 0.022, 0.026, 0.026)) }
            }
            if !isRobot { fill(0xF58A9B, ellipse(0.5 + side * 0.235, 0.565, 0.085, 0.048), opacity: 0.5) }
        }
        if skin == .bear { fill(skin.belly, ellipse(0.5, 0.585, 0.19, 0.13)) }
        if !isRobot, !isGhost { fill(skin == .midnight ? 0xF2A7B5 : 0x7A4B4B, ellipse(0.5, 0.55, 0.045, 0.03)) }
        if pose.isSmiling {
            shapes.append(PetShape(
                steps: [.move(0.455, 0.578), .quad(0.545, 0.578, control: (0.5, 0.592)), .quad(0.455, 0.578, control: (0.5, 0.672)), .close],
                paint: isRobot ? .accent : .color(0xC2485A)
            ))
        } else {
            stroke(ink, 0.016, .move(0.46, 0.578), .quad(0.5, 0.578, control: (0.48, 0.603)), .quad(0.54, 0.578, control: (0.52, 0.603)))
        }

        // Headphones in the colour of the song.
        let top = isRobot || isGhost ? 0.09 : 0.115
        stroke(.accent, 0.042, .move(0.155, 0.46), .quad(0.5, top + 0.075, control: (0.165, top + 0.085)), .quad(0.845, 0.46, control: (0.835, top + 0.085)))
        for side in [-1.0, 1.0] {
            let x = 0.5 + side * 0.35
            shapes.append(PetShape(steps: [.box(x: x - 0.055, y: 0.40, width: 0.11, height: 0.19, radius: 0.05)], paint: .accent))
            fill(0xFFFFFF, .box(x: x - 0.02 + side * 0.012, y: 0.43, width: 0.026, height: 0.13, radius: 0.013), opacity: 0.35)
        }

        // Small paws, up while it dances.
        if !isGhost {
            let up = pose.isSmiling ? 0.075 : 0
            for side in [-1.0, 1.0] {
                fill(isRobot ? skin.shade : skin.fur, ellipse(0.5 + side * (0.21 + up * 0.7), 0.775 - up, 0.105, 0.095))
            }
        }
        return shapes
    }
}

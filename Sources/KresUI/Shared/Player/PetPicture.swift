import RushCore
import SwiftUI

/// The pet in one pose, filling a box that is as wide as it is high. A jump or a lean goes over its edges.
struct PetPicture: View {
    let skin: PetSkin
    var pose = PetPose()
    let accent: Color

    /// What a Canvas draws outside of itself is cut off, so it gets this share more around the box.
    private static let room = 0.35

    var body: some View {
        GeometryReader { box in
            let scale = min(box.size.width, box.size.height)
            let room = scale * Self.room
            picture(scale: scale, room: room)
                .frame(width: box.size.width + room * 2, height: box.size.height + room * 2)
                .offset(x: -room, y: -room)
        }
        .allowsHitTesting(false)
    }

    private func picture(scale: CGFloat, room: CGFloat) -> some View {
        Canvas { canvas, size in
            var pet = canvas
            // It moves around its feet.
            pet.translateBy(x: size.width / 2, y: size.height - room - pose.hop * scale)
            pet.rotate(by: .degrees(pose.lean))
            pet.scaleBy(x: (pose.facesLeft ? -1 : 1) * (1 + pose.squash * 0.7) * scale, y: (1 - pose.squash) * scale)
            pet.translateBy(x: -0.5, y: -1)
            for shape in PetDrawing.shapes(skin, pose: pose) {
                var ink = pet
                ink.opacity = shape.opacity
                let color = shape.paint.color(accent: accent)
                if let line = shape.line {
                    ink.stroke(shape.path, with: .color(color), style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
                } else {
                    ink.fill(shape.path, with: .color(color))
                }
            }
        }
    }
}

private extension PetShape.Paint {
    func color(accent: Color) -> Color {
        switch self {
        case .accent: accent
        case .color(let hex):
            Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
    }
}

private extension PetShape {
    var path: Path {
        Path { path in
            for step in steps {
                switch step {
                case .move(let x, let y): path.move(to: CGPoint(x: x, y: y))
                case .line(let x, let y): path.addLine(to: CGPoint(x: x, y: y))
                case .quad(let x, let y, let control):
                    path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: control.0, y: control.1))
                case .ellipse(let x, let y, let width, let height):
                    path.addEllipse(in: CGRect(x: x, y: y, width: width, height: height))
                case .box(let x, let y, let width, let height, let radius):
                    path.addRoundedRect(
                        in: CGRect(x: x, y: y, width: width, height: height), cornerSize: CGSize(width: radius, height: radius)
                    )
                case .close: path.closeSubpath()
                }
            }
        }
    }
}

extension PetSkin {
    var name: LocalizedStringKey {
        switch self {
        case .cream: "Cream Cat"
        case .midnight: "Midnight Cat"
        case .bunny: "Bunny"
        case .bear: "Bear"
        case .ghost: "Ghost"
        case .robot: "Robot"
        }
    }
}

/// The choice of a pet, each shown as it looks.
struct PetChooser: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(spacing: 8) {
            ForEach(PetSkin.allCases) { skin in
                let isChosen = appState.extras.petSkin == skin
                Button { appState.extras.petSkin = skin } label: {
                    PetPicture(skin: skin, accent: appState.accent)
                        .frame(width: 58, height: 58)
                        .padding(6)
                        .background(
                            isChosen ? AnyShapeStyle(appState.accent.opacity(0.28)) : AnyShapeStyle(.white.opacity(0.05)),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .rushHairlineBorder(
                            RoundedRectangle(cornerRadius: 12, style: .continuous),
                            color: isChosen ? appState.accent : RushTheme.strongHairline
                        )
                }
                .buttonStyle(RushPressStyle())
                .iconHelp(skin.name)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
    }
}

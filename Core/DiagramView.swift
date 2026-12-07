import SwiftUI
import Charts

struct DiagramView: View {
    let diagram: Diagram
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        if diagram.points.count > 1 {
            if diagram.showsAxes {
                Chart {
                    ForEach(diagram.points.indices, id: \.self) { index in
                        let point = diagram.points[index]
                        LineMark(x: .value("x", point.x), y: .value("y", point.y))
                            .foregroundStyle(theme.accent)
                        if !point.label.isEmpty {
                            PointMark(x: .value("x", point.x), y: .value("y", point.y))
                                .foregroundStyle(theme.accent)
                                .annotation(position: .top) { Text(point.label).font(.caption) }
                        }
                    }
                }
                .frame(height: 175)
                .accessibilityLabel("График")
            } else {
                Canvas { context, size in
                    let minX = diagram.points.map(\.x).min() ?? 0
                    let maxX = diagram.points.map(\.x).max() ?? 0
                    let minY = diagram.points.map(\.y).min() ?? 0
                    let maxY = diagram.points.map(\.y).max() ?? 0
                    let scale = min(max(1, size.width - 44) / max(1, maxX - minX),
                                    max(1, size.height - 44) / max(1, maxY - minY))
                    let left = (size.width - (maxX - minX) * scale) / 2
                    let bottom = (size.height + (maxY - minY) * scale) / 2
                    let corners = diagram.points.map { point in
                        CGPoint(x: left + (point.x - minX) * scale, y: bottom - (point.y - minY) * scale)
                    }
                    guard let first = corners.first else { return }
                    let path = Path { path in
                        path.move(to: first)
                        path.addLines(Array(corners.dropFirst()))
                        if diagram.closed { path.closeSubpath() }
                    }
                    context.stroke(path, with: .color(theme.accent), lineWidth: 2)
                    for (point, center) in zip(diagram.points, corners) where !point.label.isEmpty {
                        context.draw(Text(point.label).font(.caption.bold()), at: CGPoint(x: center.x, y: center.y - 14))
                    }
                }
                .frame(height: 160)
                .accessibilityLabel("Чертёж: \(diagram.points.map(\.label).joined(separator: ", "))")
            }
        }
    }
}

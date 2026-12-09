import AppKit
import SwiftUI

// Marca do Clipport (Figma, página 03, componentes Brand/*): a escotilha da família Port com
// dois cartões amarelos (a área de transferência) no vidro rosa. Medidas do Figma numa tela de 1024.

private let pink = Color(hex: 0xEC4899)
private let wine = Color(hex: 0x500724)
private let yellow = Color(hex: 0xFDE047)
private let blush = Color(hex: 0xFCE7F3)

/// Ícone do app desenhado em vetor. `size` é o lado do quadro (1024 no Figma).
public struct ClipportIcon: View {
    let size: CGFloat
    public init(size: CGFloat = 1024) { self.size = size }

    public var body: some View {
        let k = size / 1024
        ZStack(alignment: .topLeading) {
            // Squircle na grade de ícones do macOS (824 com margem de 100).
            RoundedRectangle(cornerRadius: 185 * k, style: .continuous)
                .fill(LinearGradient(colors: [pink, wine], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 824 * k, height: 824 * k)
                .shadow(color: .black.opacity(0.3), radius: 14 * k, y: 12 * k)
                .offset(x: 100 * k, y: 100 * k)
            // Anel metálico.
            Circle()
                .fill(LinearGradient(colors: [Color(hex: 0xF8FAFC), Color(hex: 0x94A3B8)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 600 * k, height: 600 * k)
                .offset(x: 212 * k, y: 212 * k)
            // Oito parafusos.
            ForEach(0..<8, id: \.self) { i in
                let a = Double(i) * .pi / 4 - .pi / 2
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: 0xCBD5E1), Color(hex: 0x475569)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 34 * k, height: 34 * k)
                    .offset(x: (512 + 267.5 * cos(a) - 17) * k, y: (512 + 267.5 * sin(a) - 17) * k)
            }
            // Vidro.
            Circle()
                .fill(LinearGradient(colors: [Color(hex: 0x831843), Color(hex: 0x1A0510)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(Color(hex: 0x0F172A), lineWidth: 6 * k))
                .frame(width: 464 * k, height: 464 * k)
                .offset(x: 280 * k, y: 280 * k)
            // Cartão de trás (contorno a 55 %).
            RoundedRectangle(cornerRadius: 26 * k, style: .continuous)
                .stroke(yellow.opacity(0.55), lineWidth: 22 * k)
                .frame(width: 164 * k, height: 204 * k)
                .offset(x: 452 * k, y: 386 * k)
            // Cartão da frente.
            RoundedRectangle(cornerRadius: 26 * k, style: .continuous)
                .fill(Color(hex: 0x3B0A22))
                .overlay(RoundedRectangle(cornerRadius: 26 * k, style: .continuous).stroke(yellow, lineWidth: 26 * k))
                .frame(width: 164 * k, height: 204 * k)
                .offset(x: 408 * k, y: 430 * k)
            // Prendedor.
            RoundedRectangle(cornerRadius: 12 * k, style: .continuous)
                .fill(yellow)
                .frame(width: 64 * k, height: 38 * k)
                .offset(x: 458 * k, y: 410 * k)
            // Duas linhas de texto.
            Path { p in
                p.move(to: CGPoint(x: 450 * k, y: 518 * k)); p.addLine(to: CGPoint(x: 530 * k, y: 518 * k))
                p.move(to: CGPoint(x: 450 * k, y: 566 * k)); p.addLine(to: CGPoint(x: 506 * k, y: 566 * k))
            }
            .stroke(yellow, style: StrokeStyle(lineWidth: 22 * k, lineCap: .round))
            // Reflexo no vidro.
            Ellipse()
                .fill(Color.white.opacity(0.06))
                .frame(width: 300 * k, height: 150 * k)
                .rotationEffect(.degrees(25))
                .offset(x: 312 * k, y: 370 * k)
        }
        .frame(width: size, height: size, alignment: .topLeading)
    }
}

/// Ícone de template da barra de menu (18 pt, Figma "Brand/Clipport Menu Bar Icon").
public enum ClipportMenuBarIcon {
    /// Imagem de template (preto + alfa); o macOS pinta claro/escuro. `flipped` = coordenadas do Figma.
    @MainActor public static let templateImage: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            // Cartão de trás, a 50 %.
            NSColor.black.withAlphaComponent(0.5).setStroke()
            let back = NSBezierPath(roundedRect: NSRect(x: 6.5, y: 2.5, width: 8, height: 10), xRadius: 1.8, yRadius: 1.8)
            back.lineWidth = 1.3
            back.stroke()
            // Apaga o canto do cartão de trás que fica atrás do da frente.
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(roundedRect: NSRect(x: 2.75, y: 4.25, width: 9.5, height: 12), xRadius: 2.4, yRadius: 2.4).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            // Cartão da frente.
            NSColor.black.set()
            let front = NSBezierPath(roundedRect: NSRect(x: 3.5, y: 5, width: 8, height: 10.5), xRadius: 1.8, yRadius: 1.8)
            front.lineWidth = 1.5
            front.stroke()
            // Prendedor.
            NSBezierPath(roundedRect: NSRect(x: 5.5, y: 3.8, width: 4, height: 2.4), xRadius: 0.9, yRadius: 0.9).fill()
            // Linhas.
            let lines = NSBezierPath()
            lines.move(to: NSPoint(x: 5.8, y: 10.3)); lines.line(to: NSPoint(x: 9.4, y: 10.3))
            lines.move(to: NSPoint(x: 5.8, y: 12.6)); lines.line(to: NSPoint(x: 8.0, y: 12.6))
            lines.lineWidth = 1.3
            lines.lineCapStyle = .round
            lines.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Clipport"
        return image
    }()
}

/// Banner do README (1280×640, Figma "README Banner").
public struct ClipportBanner: View {
    public init() {}
    public var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [wine, Color(hex: 0x9D174D)], startPoint: .leading, endPoint: .trailing)
            ClipportIcon(size: 410).offset(x: 20, y: 115)
            Text("Clipport").font(.system(size: 88, weight: .bold)).foregroundStyle(.white).offset(x: 470, y: 200)
            Text("Área de transferência nativa para Mac").font(.system(size: 34, weight: .semibold))
                .foregroundStyle(blush).offset(x: 474, y: 310)
            Text("Histórico · Pinboards · Pilha · Sem conta").font(.system(size: 22, weight: .medium))
                .foregroundStyle(yellow).offset(x: 474, y: 388)
        }
        .frame(width: 1280, height: 640, alignment: .topLeading)
    }
}

/// Fundo da janela do .dmg (660×400, Figma "DMG Background"). Os ícones ficam em (165,190) e
/// (495,190), posicionados pelo scripts/release.sh; aqui só o fundo, a seta e as instruções.
public struct ClipportDMGBackground: View {
    public init() {}
    public var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [wine, Color(hex: 0x9D174D)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Text("Arraste o Clipport para Aplicativos")
                .font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 660).offset(y: 44)
            Path { p in
                p.move(to: CGPoint(x: 270, y: 190)); p.addLine(to: CGPoint(x: 390, y: 190))
                p.move(to: CGPoint(x: 370, y: 174)); p.addLine(to: CGPoint(x: 392, y: 190)); p.addLine(to: CGPoint(x: 370, y: 206))
            }
            .stroke(yellow, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            Text("Na primeira abertura: Ajustes do Sistema → Privacidade e Segurança → Abrir Mesmo Assim")
                .font(.system(size: 12)).foregroundStyle(blush)
                .frame(width: 660).offset(y: 330)
            LinearGradient(colors: [pink, yellow], startPoint: .leading, endPoint: .trailing)
                .frame(width: 660, height: 6).offset(y: 394)
        }
        .frame(width: 660, height: 400, alignment: .topLeading)
    }
}

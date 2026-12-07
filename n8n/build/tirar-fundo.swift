// Tira o fundo de uma foto (recorta a pessoa ou a peça) usando o Vision do macOS, sem serviço externo.
// Uso: swift n8n/build/tirar-fundo.swift ENTRADA.jpg SAIDA.png   (a saída é um PNG com fundo transparente)
import Foundation
import Vision
import CoreImage

let args = CommandLine.arguments
guard args.count == 3 else { FileHandle.standardError.write("uso: tirar-fundo ENTRADA SAIDA.png\n".data(using: .utf8)!); exit(2) }
guard let entrada = CIImage(contentsOf: URL(fileURLWithPath: args[1])) else { FileHandle.standardError.write("não abriu a imagem\n".data(using: .utf8)!); exit(1) }

let pedido = VNGenerateForegroundInstanceMaskRequest()
let handler = VNImageRequestHandler(ciImage: entrada)
do {
    try handler.perform([pedido])
    guard let r = pedido.results?.first else { FileHandle.standardError.write("nenhum objeto em destaque\n".data(using: .utf8)!); exit(3) }
    let recorte = try r.generateMaskedImage(ofInstances: r.allInstances, from: handler, croppedToInstancesExtent: false)
    let img = CIImage(cvPixelBuffer: recorte)
    let ctx = CIContext()
    try ctx.writePNGRepresentation(of: img, to: URL(fileURLWithPath: args[2]), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
} catch {
    FileHandle.standardError.write("erro: \(error)\n".data(using: .utf8)!); exit(1)
}

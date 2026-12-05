import Foundation
import CryptoKit
let folder = URL(fileURLWithPath:CommandLine.arguments[1])
let config = try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:"Updates/config.json"))) as! [String:String]
let key = try Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:config["publicEDKey"]!)!)
let metadata = try JSONSerialization.jsonObject(with:Data(contentsOf:folder.appendingPathComponent("verification.json"))) as! [String:Any]
for file in metadata["files"] as! [[String:Any]] {
    let name = file["file"] as! String
    let full = try Data(contentsOf:folder.appendingPathComponent(name))
    let data = Data(full.prefix(file["length"] as! Int))
    let signature = Data(base64Encoded:file["signature"] as! String)!
    guard key.isValidSignature(signature,for:data) else { fatalError("Invalid signature: \(name)") }
    var tampered = data; tampered[tampered.startIndex] ^= 1
    guard !key.isValidSignature(signature,for:tampered) else { fatalError("Accepted tampered \(name)") }
    print("PASS public-key signature verified; tampered bytes rejected: \(name)")
}

import Foundation
import SwiftUI

public extension String {
    var localized: String {
        return LuneLocalization.string(self)
    }
    
    func localized(_ args: CVarArg...) -> String {
        let format = LuneLocalization.string(self)
        return String(format: format, arguments: args)
    }
}

public struct LuneLocalization {
    // O iOS já escolhe o idioma. Não comparar resultado com a chave: em inglês eles são iguais.
    public static func string(_ key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }
}

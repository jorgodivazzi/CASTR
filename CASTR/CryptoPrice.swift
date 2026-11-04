import Foundation
import CoreFoundation
import SwiftUI
import UIKit

// mempool.space is the built-in Bitcoin source. Additional assets are
// discovered from the JSON returned by each user-configured HTTPS endpoint.
enum CryptoAsset: String, CaseIterable, Identifiable, Codable {
    case bitcoin = "BTC"
    var id: String { rawValue }
    var name: String { "Bitcoin" }
    var apiCoinID: String { "bitcoin" }
}

enum CryptoFiat: String, CaseIterable, Identifiable, Codable {
    case eur = "EUR"
    case usd = "USD"

    var id: String { rawValue }
    var name: String { self == .eur ? "Euro (€)" : "US-Dollar ($)" }
}

struct CryptoPriceOption: Codable, Hashable, Identifiable {
    var path: String
    var assetName: String
    var currencyCode: String
    var currencyDetected: Bool

    var id: String { path }
    var label: String {
        let currency = currencyDetected ? currencyCode : "Währung wählen"
        return "\(assetName) · \(currency) · \(path)"
    }
}

struct CryptoPriceSelection: Codable, Hashable, Identifiable {
    var id: String
    var apiURL: String
    var jsonPath: String
    var assetName: String
    var currencyCode: String
    var options: [CryptoPriceOption]
    var includedInRotation: Bool

    var selectedOption: CryptoPriceOption? {
        options.first(where: { $0.path == jsonPath })
    }
    var currentAssetName: String {
        guard let selectedOption, selectedOption.assetName != "Kurs" else { return assetName }
        return selectedOption.assetName
    }
    var currentCurrencyCode: String {
        guard let selectedOption, selectedOption.currencyDetected else { return currencyCode }
        return selectedOption.currencyCode
    }
    var needsManualCurrency: Bool { selectedOption?.currencyDetected != true }
    var isReady: Bool {
        guard let url = URL(string: apiURL),
              url.scheme?.lowercased() == "https",
              url.host != nil,
              !jsonPath.isEmpty else { return false }
        return options.contains(where: { $0.path == jsonPath })
    }

    init(
        id: String = UUID().uuidString,
        apiURL: String = "",
        jsonPath: String = "",
        assetName: String = "Kurs",
        currencyCode: String = CryptoFiat.usd.rawValue,
        options: [CryptoPriceOption] = [],
        includedInRotation: Bool = true
    ) {
        self.id = id
        self.apiURL = apiURL
        self.jsonPath = jsonPath
        self.assetName = assetName
        self.currencyCode = currencyCode
        self.options = options
        self.includedInRotation = includedInRotation
    }

    private enum CodingKeys: String, CodingKey {
        case id, apiURL, jsonPath, assetName, currencyCode, options, includedInRotation
        case assetCode
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        apiURL = try values.decodeIfPresent(String.self, forKey: .apiURL) ?? ""
        jsonPath = try values.decodeIfPresent(String.self, forKey: .jsonPath) ?? ""
        let legacyAsset = try values.decodeIfPresent(String.self, forKey: .assetCode)
        assetName = try values.decodeIfPresent(String.self, forKey: .assetName)
            ?? Self.displayName(for: legacyAsset ?? "Kurs")
        let savedCurrency = try values.decodeIfPresent(String.self, forKey: .currencyCode) ?? "USD"
        currencyCode = CryptoFiat(rawValue: savedCurrency)?.rawValue ?? "USD"
        options = try values.decodeIfPresent([CryptoPriceOption].self, forKey: .options) ?? []
        includedInRotation = try values.decodeIfPresent(Bool.self, forKey: .includedInRotation) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(apiURL, forKey: .apiURL)
        try values.encode(jsonPath, forKey: .jsonPath)
        try values.encode(assetName, forKey: .assetName)
        try values.encode(currencyCode, forKey: .currencyCode)
        try values.encode(options, forKey: .options)
        try values.encode(includedInRotation, forKey: .includedInRotation)
    }

    private static func displayName(for code: String) -> String {
        switch code.uppercased() {
        case "BTC": "Bitcoin"
        case "ETH": "Ethereum"
        case "SOL": "Solana"
        case "LTC": "Litecoin"
        case "DOGE": "Dogecoin"
        default: code == "Kurs" ? "Kurs" : code
        }
    }
}

private enum CryptoPriceError: LocalizedError {
    case unsupportedAsset
    case invalidURL
    case insecureURL
    case httpStatus(Int)
    case missingPrice

    var errorDescription: String? {
        switch self {
        case .unsupportedAsset:
            "mempool.space liefert nur Bitcoin-Kurse."
        case .invalidURL:
            "Die API-URL ist ungültig."
        case .insecureURL:
            "Die eigene API muss HTTPS verwenden."
        case .httpStatus(let code):
            "Die Preis-API antwortete mit HTTP \(code)."
        case .missingPrice:
            "Im API-Ergebnis wurde kein gültiger Preis gefunden."
        }
    }
}

enum CryptoPriceClient {
    private struct NumericLeaf {
        let path: String
        let value: Double
    }

    private static let unsupportedFiatCodes: Set<String> = ["GBP", "CHF", "CAD", "AUD", "JPY"]
    private static let ignoredPathKeys: Set<String> = [
        "data", "result", "results", "prices", "price", "rate", "value", "current_price",
        "market_data", "quote", "ticker", "last", "amount", "timestamp", "time",
        "date", "volume", "change", "market_cap", "updated_at"
    ]

    static func price(
        asset: CryptoAsset,
        currency: CryptoFiat,
        useCustomAPI: Bool,
        urlTemplate: String,
        jsonPath: String
    ) async throws -> Double {
        guard asset == .bitcoin else { throw CryptoPriceError.unsupportedAsset }
        if !useCustomAPI {
            let prices = try await mempoolPrices()
            guard let value = prices[currency.rawValue] else { throw CryptoPriceError.missingPrice }
            return value
        }

        let expandedURL = urlTemplate
            .replacingOccurrences(of: "{symbol}", with: asset.rawValue)
            .replacingOccurrences(of: "{coin}", with: asset.apiCoinID)
            .replacingOccurrences(of: "{currency}", with: currency.rawValue)
            .replacingOccurrences(of: "{currencyLower}", with: currency.rawValue.lowercased())
        let object = try await jsonResponse(url: expandedURL)
        guard let value = number(at: jsonPath, in: object), value.isFinite, value > 0 else {
            throw CryptoPriceError.missingPrice
        }
        return value
    }

    static func price(
        url: String,
        jsonPath: String
    ) async throws -> Double {
        let object = try await jsonResponse(url: url)
        guard let value = number(at: jsonPath, in: object), value.isFinite, value > 0 else {
            throw CryptoPriceError.missingPrice
        }
        return value
    }

    static func discoverOptions(url: String) async throws -> [CryptoPriceOption] {
        let object = try await jsonResponse(url: url)
        var leaves: [NumericLeaf] = []
        collectNumericLeaves(object, path: [], into: &leaves)
        guard !leaves.isEmpty else { throw CryptoPriceError.missingPrice }

        let metadataAsset = firstString(in: object, keys: ["asset", "coin", "symbol", "ticker", "base"])
        let metadataCurrency = firstString(in: object, keys: ["currency", "quote", "vs_currency"])
            .flatMap(normalizedCurrency)
        let urlAsset = inferredAsset(from: url)
        let options = leaves.compactMap { leaf -> CryptoPriceOption? in
            let segments = leaf.path.split(separator: ".").map(String.init)
            let upperSegments = segments.map { $0.uppercased().replacingOccurrences(of: "-", with: "_") }

            if upperSegments.contains(where: { unsupportedFiatCodes.contains($0) }) { return nil }
            let pathCurrency = upperSegments.first(where: { $0 == "EUR" || $0 == "USD" })
            let currencyCode = pathCurrency ?? metadataCurrency
            let assetSegment = segments.reversed().first { segment in
                let token = segment.lowercased().replacingOccurrences(of: "-", with: "_")
                return !ignoredPathKeys.contains(token)
                    && !["eur", "usd"].contains(token)
                    && !unsupportedFiatCodes.map({ $0.lowercased() }).contains(token)
                    && Int(token) == nil
            }
            let foundAsset = assetSegment ?? metadataAsset ?? urlAsset
            let assetName = displayAssetName(foundAsset)
            let path = leaf.path.isEmpty ? "$" : leaf.path
            return CryptoPriceOption(
                path: path,
                assetName: assetName,
                currencyCode: currencyCode ?? CryptoFiat.usd.rawValue,
                currencyDetected: currencyCode != nil
            )
        }
        guard !options.isEmpty else { throw CryptoPriceError.missingPrice }
        return Array(options.prefix(100))
    }

    private static func mempoolPrices() async throws -> [String: Double] {
        let url = URL(string: "https://mempool.space/api/v1/prices")!
        let (data, response) = try await PrivacyNetwork.session.data(from: url)
        try validate(response)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CryptoPriceError.missingPrice
        }
        return object.compactMapValues { value in
            guard let number = value as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID(),
                  number.doubleValue.isFinite,
                  number.doubleValue > 0 else { return nil }
            return number.doubleValue
        }
    }

    private static func jsonResponse(url rawURL: String) async throws -> Any {
        guard !rawURL.contains("{"), !rawURL.contains("}") else { throw CryptoPriceError.invalidURL }
        guard let url = URL(string: rawURL), url.scheme?.lowercased() == "https", url.host != nil else {
            throw CryptoPriceError.insecureURL
        }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        let (data, response) = try await PrivacyNetwork.session.data(for: request)
        try validate(response)
        return try JSONSerialization.jsonObject(with: data)
    }

    private static func collectNumericLeaves(_ value: Any, path: [String], into leaves: inout [NumericLeaf]) {
        if let object = value as? [String: Any] {
            for key in object.keys.sorted() {
                guard let child = object[key] else { continue }
                collectNumericLeaves(child, path: path + [key], into: &leaves)
            }
            return
        }
        if let array = value as? [Any] {
            for (index, child) in array.enumerated() {
                collectNumericLeaves(child, path: path + [String(index)], into: &leaves)
            }
            return
        }

        let number: Double?
        if let boxed = value as? NSNumber, CFGetTypeID(boxed) != CFBooleanGetTypeID() {
            number = boxed.doubleValue
        } else if let text = value as? String {
            number = Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
        } else {
            number = nil
        }
        guard let number, number.isFinite, number > 0 else { return }
        leaves.append(NumericLeaf(path: path.joined(separator: "."), value: number))
    }

    private static func firstString(in value: Any, keys: [String]) -> String? {
        guard let object = value as? [String: Any] else { return nil }
        for key in keys {
            if let value = object.first(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame })?.value as? String,
               !value.isEmpty { return value }
        }
        for key in ["data", "result", "ticker"] {
            if let child = object.first(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame })?.value,
               let found = firstString(in: child, keys: keys) { return found }
        }
        return nil
    }

    private static func normalizedCurrency(_ raw: String) -> String? {
        let code = raw.uppercased()
        return ["EUR", "USD"].contains(code) ? code : nil
    }

    private static func inferredAsset(from url: String) -> String? {
        let tokens = url.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        return tokens.first(where: { assetTokenMap[$0] != nil })
    }

    private static let assetTokenMap: [String: String] = [
        "btc": "Bitcoin", "xbt": "Bitcoin", "bitcoin": "Bitcoin",
        "eth": "Ethereum", "ethereum": "Ethereum",
        "sol": "Solana", "solana": "Solana",
        "ltc": "Litecoin", "litecoin": "Litecoin",
        "doge": "Dogecoin", "dogecoin": "Dogecoin",
        "lightning": "Lightning", "lightningnetwork": "Lightning", "lnbtc": "Lightning"
    ]

    private static func displayAssetName(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "Kurs" }
        let token = raw.lowercased().replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
        if let known = assetTokenMap[token] { return known }
        return raw.count <= 8 ? raw.uppercased() : raw.replacingOccurrences(of: "_", with: " ").capitalized
    }

    private static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw CryptoPriceError.httpStatus((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    private static func number(at path: String, in root: Any) -> Double? {
        if path.isEmpty || path == "$" { return numericValue(root) }
        let components = path.split(separator: ".").map(String.init)
        guard !components.isEmpty else { return nil }
        var value = root
        for component in components {
            if let object = value as? [String: Any], let next = object[component] {
                value = next
            } else if let array = value as? [Any], let index = Int(component), array.indices.contains(index) {
                value = array[index]
            } else {
                return nil
            }
        }
        return numericValue(value)
    }

    private static func numericValue(_ value: Any) -> Double? {
        if let number = value as? NSNumber {
            guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            return number.doubleValue
        }
        if let text = value as? String { return Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }
}

enum CASTRBrandMetrics {
    static let cGlyphHeightEm: CGFloat = 0.562
    static let wordmarkGlyphHeightEm: CGFloat = 0.740
    static let cBaselineAdjustmentEm: CGFloat = 0.0117
    static let glyphTopInLineEm: CGFloat = 0.3909

    static func wordmarkFontSize(for size: CGFloat) -> CGFloat { size * 1.2 }
    static func cFontSize(for size: CGFloat) -> CGFloat {
        wordmarkFontSize(for: size) * wordmarkGlyphHeightEm / cGlyphHeightEm
    }
    static func glyphHeight(for size: CGFloat) -> CGFloat {
        wordmarkFontSize(for: size) * wordmarkGlyphHeightEm
    }
}

struct CryptoPriceTickerView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var wordmarkSize: CGFloat = 35
    @AppStorage("castr.priceTicker.currency") private var currencyCode = CryptoFiat.eur.rawValue
    @AppStorage("castr.priceTicker.additionalSelections") private var additionalSelectionsJSON = "[]"
    @AppStorage("castr.priceTicker.customAPI.enabled") private var useCustomAPI = false
    @AppStorage("castr.priceTicker.customAPI.url") private var urlTemplate = ""
    @AppStorage("castr.priceTicker.customAPI.jsonPath") private var jsonPath = "price"
    @AppStorage("castr.priceTicker.customAPI.refreshVersion") private var refreshVersion = 0
    @AppStorage("castr.priceTicker.customAPI.only") private var onlyCustomAPI = false

    @State private var pricesBySelectionID: [String: Double] = [:]
    @State private var failedSelectionIDs: Set<String> = []
    @State private var hasLoadedPrices = false
    @State private var activeSelectionIndex = 0
    @State private var flipAngle = 0.0

    private var primarySelection: CryptoPriceSelection {
        CryptoPriceSelection(
            id: "primary",
            assetName: "Bitcoin",
            currencyCode: CryptoFiat(rawValue: currencyCode)?.rawValue ?? CryptoFiat.eur.rawValue
        )
    }
    private var additionalSelections: [CryptoPriceSelection] {
        guard let data = additionalSelectionsJSON.data(using: .utf8),
              let values = try? JSONDecoder().decode([CryptoPriceSelection].self, from: data) else { return [] }
        return Array(values.prefix(2))
    }
    private var tickerSelections: [CryptoPriceSelection] {
        let ownQuotes = additionalSelections.filter { $0.includedInRotation && $0.isReady }
        if onlyCustomAPI {
            let primaryOwn = useCustomAPI ? [primarySelection] : []
            return primaryOwn + ownQuotes
        }
        return [primarySelection] + ownQuotes
    }
    private var renderedSelections: [CryptoPriceSelection] {
        tickerSelections.isEmpty
            ? [CryptoPriceSelection(id: "no-custom-api", assetName: "Eigene API")]
            : tickerSelections
    }
    private var displaySelection: CryptoPriceSelection {
        renderedSelections[min(activeSelectionIndex, renderedSelections.count - 1)]
    }
    private var displayPrice: Double? { pricesBySelectionID[displaySelection.id] }
    private var tickerFontSize: CGFloat { wordmarkSize * 0.62 }
    private var tickerFont: UIFont {
        let systemFont = UIFont.systemFont(ofSize: tickerFontSize, weight: .bold)
        let descriptor = systemFont.fontDescriptor.withDesign(.rounded) ?? systemFont.fontDescriptor
        return UIFont(descriptor: descriptor, size: tickerFontSize)
    }
    private var tickerGlyphHeight: CGFloat { tickerFont.capHeight }
    private var tickerBoxHeight: CGFloat { CASTRBrandMetrics.glyphHeight(for: wordmarkSize) }
    private var priceTaskID: String {
        "\(currencyCode)-\(useCustomAPI)-\(urlTemplate)-\(jsonPath)-\(refreshVersion)-\(onlyCustomAPI)-\(additionalSelectionsJSON)-\(scenePhase)"
    }
    private var rotationTaskID: String {
        "\(renderedSelections.map(\.id).joined(separator: "|"))-\(scenePhase)-\(reduceMotion)"
    }
    private var currencyForDisplay: String {
        (CryptoFiat(rawValue: displaySelection.currentCurrencyCode) ?? .usd).rawValue
    }

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            CryptoQuoteMark(assetName: displaySelection.currentAssetName, size: tickerGlyphHeight)
                .frame(width: tickerGlyphHeight, height: tickerGlyphHeight)
            Group {
                if let displayPrice {
                    Text(displayPrice, format: .currency(code: currencyForDisplay).precision(.fractionLength(0)))
                } else if failedSelectionIDs.contains(displaySelection.id) {
                    Text("API-Fehler")
                        .font(.system(size: min(tickerFontSize * 0.74, 16), weight: .semibold, design: .rounded))
                        .foregroundStyle(.orange)
                } else if hasLoadedPrices {
                    Text("—").foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.mini)
                }
            }
            .font(.system(size: tickerFontSize, weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .frame(height: tickerGlyphHeight, alignment: .center)
        .rotation3DEffect(.degrees(flipAngle), axis: (x: 1, y: 0, z: 0), perspective: 0.35)
        .frame(height: tickerBoxHeight, alignment: .center)
        .padding(.horizontal, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .task(id: priceTaskID) {
            guard scenePhase == .active else { return }
            pricesBySelectionID = [:]
            failedSelectionIDs = []
            hasLoadedPrices = false
            await refreshPrices()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(300)) } catch { return }
                await refreshPrices()
            }
        }
        .task(id: rotationTaskID) {
            activeSelectionIndex = 0
            flipAngle = 0
            guard scenePhase == .active, renderedSelections.count > 1 else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
                guard !Task.isCancelled else { return }
                let nextIndex = (activeSelectionIndex + 1) % renderedSelections.count
                if reduceMotion {
                    activeSelectionIndex = nextIndex
                    continue
                }
                withAnimation(.easeIn(duration: 0.22)) { flipAngle = -88 }
                do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
                guard !Task.isCancelled else { return }
                activeSelectionIndex = nextIndex
                flipAngle = 88
                withAnimation(.easeOut(duration: 0.22)) { flipAngle = 0 }
            }
        }
    }

    private func refreshPrices() async {
        guard !tickerSelections.isEmpty else {
            pricesBySelectionID = [:]
            failedSelectionIDs = ["no-custom-api"]
            hasLoadedPrices = true
            return
        }

        var loaded: [String: Double] = [:]
        var failed: Set<String> = []
        for selection in tickerSelections {
            do {
                let value: Double
                if selection.id == "primary" {
                    value = try await CryptoPriceClient.price(
                        asset: .bitcoin,
                        currency: CryptoFiat(rawValue: currencyCode) ?? .eur,
                        useCustomAPI: useCustomAPI,
                        urlTemplate: urlTemplate,
                        jsonPath: jsonPath
                    )
                } else {
                    value = try await CryptoPriceClient.price(
                        url: selection.apiURL,
                        jsonPath: selection.jsonPath
                    )
                }
                guard !Task.isCancelled else { return }
                loaded[selection.id] = value
            } catch {
                failed.insert(selection.id)
            }
        }
        guard !Task.isCancelled else { return }
        pricesBySelectionID = loaded
        failedSelectionIDs = failed
        hasLoadedPrices = true
    }

    private var accessibilityText: String {
        if failedSelectionIDs.contains(displaySelection.id) {
            return "API-Fehler für \(displaySelection.currentAssetName)"
        }
        guard let displayPrice else {
            return "\(displaySelection.currentAssetName), Kurs nicht verfügbar"
        }
        let formatted = displayPrice.formatted(.currency(code: currencyForDisplay).precision(.fractionLength(0)))
        return "\(displaySelection.currentAssetName), \(formatted)"
    }
}

private struct CryptoQuoteMark: View {
    let assetName: String
    let size: CGFloat

    private var normalizedName: String { assetName.lowercased() }
    private var initials: String {
        let parts = assetName.split(whereSeparator: \.isWhitespace)
        if parts.count > 1 {
            return String(parts.prefix(2).compactMap(\.first))
        }
        return String(assetName.prefix(2)).uppercased()
    }

    var body: some View {
        Group {
            if normalizedName.contains("bitcoin") || normalizedName == "btc" {
                Circle()
                    .fill(Color(red: 0.97, green: 0.58, blue: 0.11))
                    .overlay {
                        Text("₿")
                            .font(.system(size: size * 0.72, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .rotationEffect(.degrees(-8))
                    }
            } else if normalizedName.contains("lightning") {
                Circle()
                    .fill(CASTRBrandPalette.lavender.opacity(0.85))
                    .overlay {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: size * 0.58, weight: .bold))
                            .foregroundStyle(.white)
                    }
            } else {
                Circle()
                    .fill(Color.secondary.opacity(0.24))
                    .overlay {
                        Text(initials)
                            .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
            }
        }
        .accessibilityHidden(true)
    }
}

struct CryptoPriceSettingsSection: View {
    @AppStorage("castr.priceTicker.enabled") private var showTicker = true
    @AppStorage("castr.priceTicker.currency") private var currencyCode = CryptoFiat.eur.rawValue
    @AppStorage("castr.priceTicker.customAPI.enabled") private var useCustomAPI = false
    @AppStorage("castr.priceTicker.customAPI.name") private var savedAPIName = "Eigene API"
    @AppStorage("castr.priceTicker.customAPI.url") private var savedURLTemplate = ""
    @AppStorage("castr.priceTicker.customAPI.jsonPath") private var savedJSONPath = "price"
    @AppStorage("castr.priceTicker.customAPI.refreshVersion") private var refreshVersion = 0
    @AppStorage("castr.priceTicker.customAPI.only") private var onlyCustomAPI = false
    @AppStorage("castr.priceTicker.additionalSelections") private var additionalSelectionsJSON = "[]"

    @State private var apiNameDraft = "Eigene API"
    @State private var urlTemplateDraft = ""
    @State private var jsonPathDraft = "price"
    @State private var statusMessage: String?
    @State private var statusIsSuccess = false

    private var selectedCurrency: CryptoFiat { CryptoFiat(rawValue: currencyCode) ?? .eur }
    private var additionalSelections: [CryptoPriceSelection] {
        guard let data = additionalSelectionsJSON.data(using: .utf8),
              let values = try? JSONDecoder().decode([CryptoPriceSelection].self, from: data) else { return [] }
        return Array(values.prefix(2))
    }

    var body: some View {
        Section {
            Toggle("Kurs im Header anzeigen", isOn: $showTicker)

            LabeledContent("Kryptowährung", value: "Bitcoin")
            Picker("Währung", selection: $currencyCode) {
                ForEach(CryptoFiat.allCases) { currency in
                    Text(currency.name).tag(currency.rawValue)
                }
            }

            LabeledContent("Standard-Kursquelle") {
                Text(useCustomAPI ? savedAPIName : "mempool.space")
                    .foregroundStyle(.secondary)
            }
            Toggle("Eigene Bitcoin-API verwenden", isOn: $useCustomAPI)

            if useCustomAPI {
                TextField("Name der API", text: $apiNameDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("HTTPS-URL für Bitcoin-Kurse", text: $urlTemplateDraft)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("JSON-Feld zum Preis", text: $jsonPathDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text("Bitcoin wird mit BTC sowie EUR oder USD an die URL-Vorlage übergeben. Die HTTPS-API muss ohne Anmeldung erreichbar sein; JSON-Pfad z. B. data.price.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Bitcoin-API speichern und testen", action: saveAndTest)
                    .disabled(urlTemplateDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(statusIsSuccess ? Color.green : Color.red)
                }
            }

            if useCustomAPI || !additionalSelections.isEmpty {
                Toggle("Nur eigene API-Kurse anzeigen", isOn: $onlyCustomAPI)
                Text("Aktiviert: mempool.space wird ausgeblendet. Es erscheinen nur erfolgreich eingerichtete eigene API-Kurse.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !additionalSelections.isEmpty {
                Text("ZUSÄTZLICHE KURSE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
                ForEach(additionalSelections) { selection in
                    CryptoPriceSelectionSettingsRow(
                        selection: selectionBinding(for: selection.id),
                        onRemove: { removeSelection(id: selection.id) }
                    )
                }
            }

            if additionalSelections.count < 2 {
                Button(action: addSelection) {
                    Label("Weiteren Kurs hinzufügen", systemImage: "plus.circle")
                }
                .accessibilityHint("Fügt eine eigene API als zusätzliche Kursquelle hinzu.")
            } else {
                Label("Bis zu zwei eigene Kursquellen eingerichtet", systemImage: "checkmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Text("Zusätzliche öffentliche HTTPS-JSON-APIs werden nach Preisfeldern durchsucht. Zugangsdaten und API-Schlüssel werden nicht abgefragt oder gespeichert.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("Kursanzeige")
        } footer: {
            Text(showTicker
                 ? (onlyCustomAPI
                    ? "Es werden ausschließlich eigene API-Kurse angezeigt."
                    : useCustomAPI
                        ? "Bitcoin-Kurse stammen von \(savedAPIName); weitere eingerichtete Kurse laufen in der Rotation."
                        : "Die Bitcoin-Kursquelle ist mempool.space. Zusätzliche Kurse verwenden ihre jeweils eingetragene HTTPS-API.")
                 : "Kursanzeige aus: Es erfolgen keine Kursabfragen.")
        }
        .onAppear(perform: loadDrafts)
    }

    private func selectionBinding(for id: String) -> Binding<CryptoPriceSelection> {
        Binding(
            get: {
                additionalSelections.first(where: { $0.id == id }) ?? CryptoPriceSelection(id: id)
            },
            set: { updated in
                var values = additionalSelections
                guard let index = values.firstIndex(where: { $0.id == id }) else { return }
                values[index] = updated
                storeAdditionalSelections(values)
            }
        )
    }

    private func addSelection() {
        guard additionalSelections.count < 2 else { return }
        storeAdditionalSelections(additionalSelections + [CryptoPriceSelection()])
    }

    private func removeSelection(id: String) {
        storeAdditionalSelections(additionalSelections.filter { $0.id != id })
    }

    private func storeAdditionalSelections(_ selections: [CryptoPriceSelection]) {
        guard let data = try? JSONEncoder().encode(Array(selections.prefix(2))),
              let json = String(data: data, encoding: .utf8) else { return }
        additionalSelectionsJSON = json
    }

    private func loadDrafts() {
        apiNameDraft = savedAPIName
        urlTemplateDraft = savedURLTemplate
        jsonPathDraft = savedJSONPath
        if CryptoFiat(rawValue: currencyCode) == nil { currencyCode = CryptoFiat.eur.rawValue }
    }

    private func saveAndTest() {
        savedAPIName = apiNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Eigene API" : apiNameDraft
        savedURLTemplate = urlTemplateDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        savedJSONPath = jsonPathDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        refreshVersion += 1
        statusMessage = "API wird geprüft …"
        statusIsSuccess = false

        Task {
            do {
                let price = try await CryptoPriceClient.price(
                    asset: .bitcoin,
                    currency: selectedCurrency,
                    useCustomAPI: true,
                    urlTemplate: savedURLTemplate,
                    jsonPath: savedJSONPath
                )
                statusIsSuccess = true
                statusMessage = "Verbunden · \(price.formatted(.currency(code: selectedCurrency.rawValue).precision(.fractionLength(0))))"
                refreshVersion += 1
            } catch {
                statusIsSuccess = false
                statusMessage = "API-Fehler: \(error.localizedDescription)"
            }
        }
    }
}

private struct CryptoPriceSelectionSettingsRow: View {
    @Binding var selection: CryptoPriceSelection
    let onRemove: () -> Void

    @State private var statusMessage: String?
    @State private var statusIsSuccess = false

    private var selectedOption: CryptoPriceOption? { selection.selectedOption }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(selection.isReady ? selection.currentAssetName : "Zusätzlicher Kurs")
                        .font(.subheadline.weight(.semibold))
                    if selection.isReady {
                        Text(selection.needsManualCurrency ? "Währung manuell wählen" : selection.currentCurrencyCode)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(role: .destructive, action: onRemove) {
                    Image(systemName: "minus.circle")
                        .font(.body)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Zusätzliche API entfernen")
            }

            TextField("Vollständige HTTPS-API-Adresse", text: $selection.apiURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if selection.options.count > 1 {
                Picker("Kursfeld aus API", selection: $selection.jsonPath) {
                    ForEach(selection.options) { option in
                        Text(option.label).tag(option.path)
                    }
                }
            } else if selection.options.isEmpty {
                TextField("JSON-Feld (wird bei Erkennung automatisch gesetzt)", text: $selection.jsonPath)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            if let selectedOption {
                if selectedOption.assetName == "Kurs" {
                    TextField("Kryptowährung / Kursname", text: $selection.assetName)
                        .textInputAutocapitalization(.words)
                } else {
                    LabeledContent("Erkannter Kurs", value: selectedOption.assetName)
                }
                if selectedOption.currencyDetected {
                    LabeledContent("Erkannte Währung", value: selectedOption.currencyCode)
                } else {
                    Picker("Währung", selection: $selection.currencyCode) {
                        ForEach(CryptoFiat.allCases) { currency in
                            Text(currency.name).tag(currency.rawValue)
                        }
                    }
                }
                Toggle("In Rotation anzeigen", isOn: $selection.includedInRotation)
            }

            Button {
                discoverAPIOptions()
            } label: {
                Label("API prüfen und Kursfelder erkennen", systemImage: "arrow.triangle.2.circlepath")
            }
            .disabled(selection.apiURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if let statusMessage {
                Label(statusMessage, systemImage: statusIsSuccess ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(statusIsSuccess ? Color.green : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Die öffentliche HTTPS-URL muss ohne Anmeldung direkt JSON mit numerischen Kursfeldern liefern. Erkannte EUR/USD-Kurse erscheinen automatisch als Auswahl.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 7)
        .onChange(of: selection.apiURL) { _, _ in
            selection.options = []
            selection.jsonPath = ""
            selection.includedInRotation = false
            statusMessage = nil
        }
        .onChange(of: selection.jsonPath) { _, newPath in
            guard let option = selection.options.first(where: { $0.path == newPath }) else { return }
            if option.assetName != "Kurs" { selection.assetName = option.assetName }
            if option.currencyDetected { selection.currencyCode = option.currencyCode }
        }
    }

    private func discoverAPIOptions() {
        let apiURL = selection.apiURL.trimmingCharacters(in: .whitespacesAndNewlines)
        selection.apiURL = apiURL
        statusMessage = "API wird geprüft …"
        statusIsSuccess = true

        Task {
            do {
                let options = try await CryptoPriceClient.discoverOptions(url: apiURL)
                selection.options = options
                selection.jsonPath = options[0].path
                selection.assetName = options[0].assetName
                selection.currencyCode = options[0].currencyCode
                selection.includedInRotation = true
                statusMessage = options.count == 1
                    ? "1 Kursfeld erkannt."
                    : "\(options.count) mögliche Kursfelder erkannt."
                statusIsSuccess = true
            } catch {
                statusMessage = "API-Fehler: \(error.localizedDescription)"
                statusIsSuccess = false
            }
        }
    }
}

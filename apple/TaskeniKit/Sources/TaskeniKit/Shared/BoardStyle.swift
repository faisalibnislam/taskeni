import Foundation

/// A board's tile, as in the web app (`src/shared/boardColors.ts`, `DS.BoardIcon`): one of 20
/// pastel colours with the board's icon in near-black ink on top, the same in light and dark mode.
/// The server sends each board's colour as `color_hex`; the palette here covers boards cached
/// before that and older servers, with the same stable fallback by board id as the web app.
public enum BoardStyle {
    /// The icon colour on every tile (≥10:1 on each of them).
    public static let tileInk = "#1E2120"

    /// The web app's palette, in its order (keys as stored on boards).
    public static let palette: [(key: String, hex: String)] = [
        ("pistachio", "#B9E7AE"), ("mint", "#A8EABD"), ("seafoam", "#9AEBCE"), ("aqua", "#90EBDF"),
        ("lagoon", "#8CEAEE"), ("sky", "#8EE7FC"), ("glacier", "#A6E1FE"), ("cornflower", "#B6DDFE"),
        ("periwinkle", "#C1D9FF"), ("iris", "#CBD5FF"), ("lavender", "#D6D1FF"), ("lilac", "#E2CCFF"),
        ("orchid", "#F2C5FD"), ("bubblegum", "#FDC2F0"), ("rose", "#FEC4DF"), ("blush", "#FFC6D2"),
        ("coral", "#FEC8C7"), ("salmon", "#FFC9BC"), ("peach", "#FFCBAF"), ("apricot", "#FFCD9D"),
    ]

    /// The tile colour: the server's hex when valid, else the palette colour for `key`, else the
    /// web app's stable fallback for the board id (FNV-1a over its UTF-16 code units).
    public static func hex(_ serverHex: String?, key: String? = nil, id: String) -> String {
        if let h = serverHex, h.count == 7, h.hasPrefix("#"), UInt32(h.dropFirst(), radix: 16) != nil { return h.uppercased() }
        if let key, let match = palette.first(where: { $0.key == key }) { return match.hex }
        var h: UInt32 = 0x811c9dc5
        for unit in id.utf16 {
            h ^= UInt32(unit)
            h = h &* 0x01000193
        }
        return palette[Int(h % UInt32(palette.count))].hex
    }

    /// The SF Symbol for a board icon name (the web app's Lucide names, `BOARD_ICONS` in
    /// src/shared/core.ts). Unknown names get the default board icon.
    public static func symbol(_ icon: String?) -> String {
        symbols[icon ?? ""] ?? "rectangle.split.3x1"
    }

    private static let symbols: [String: String] = [
        "columns-3": "rectangle.split.3x1", "layout-grid": "square.grid.2x2", "list": "list.bullet",
        "table-2": "tablecells", "calendar": "calendar", "calendar-days": "calendar.badge.clock",
        "clock": "clock", "repeat": "repeat", "star": "star", "flag": "flag", "folder": "folder",
        "inbox": "tray", "tag": "tag", "users": "person.2", "user": "person", "house": "house",
        "settings": "gearshape", "sliders-horizontal": "slider.horizontal.3", "message-square": "message",
        "paperclip": "paperclip", "link": "link", "lock": "lock", "eye": "eye", "bell": "bell",
        "search": "magnifyingglass", "pencil": "pencil", "copy": "doc.on.doc", "upload": "square.and.arrow.up",
        "download": "square.and.arrow.down", "circle-check": "checkmark.circle", "palette": "paintpalette",
        "calculator": "function", "megaphone": "megaphone", "briefcase": "briefcase",
        "code": "chevron.left.forwardslash.chevron.right", "rocket": "paperplane", "shopping-cart": "cart",
        "headphones": "headphones", "graduation-cap": "graduationcap", "chart-column": "chart.bar",
    ]
}

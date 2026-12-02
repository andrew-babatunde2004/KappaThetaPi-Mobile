import SwiftUI

struct CustomReactionPicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var selectedCategory = EmojiReactionCategory.allCases[0]
    @State private var didSelect = false

    let select: (String) -> Void

    private var visibleEmoji: [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let values = query.isEmpty
            ? selectedCategory.emojis
            : EmojiReactionCategory.allCases.flatMap(\.emojis)
        guard !query.isEmpty else { return values }
        return Array(Set(values.filter { emoji in
            emoji.contains(query)
                || emoji.applyingTransform(StringTransform("Any-Name"), reverse: false)?
                    .localizedCaseInsensitiveContains(query) == true
        })).sorted()
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(EmojiReactionCategory.allCases) { category in
                            Button {
                                selectedCategory = category
                            } label: {
                                Text(category.title)
                                    .font(AppFont.footnote(weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        selectedCategory == category ? AppSystemColor.insetBackground : Color.clear,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selectedCategory == category ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 8)
                .sensoryFeedback(.selection, trigger: selectedCategory)

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                        ForEach(visibleEmoji, id: \.self) { emoji in
                            Button {
                                addReaction(emoji)
                            } label: {
                                Text(emoji)
                                    .font(.system(size: 30))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("React with \(emoji)")
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("React")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search emoji")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func addReaction(_ emoji: String) {
        guard !didSelect else { return }
        didSelect = true
        select(emoji)
        dismiss()
    }
}

enum EmojiReactionCategory: String, CaseIterable, Identifiable {
    case faces, people, animals, food, activities, travel, objects, symbols, flags

    var id: Self { self }
    var title: String { rawValue.capitalized }

    var emojis: [String] {
        let values: String
        switch self {
        case .faces:
            values = "😀 😃 😄 😁 😆 😅 😂 🤣 🥲 🥹 😊 😇 🙂 🙃 😉 😌 😍 🥰 😘 😗 😙 😚 😋 😛 😝 😜 🤪 🤨 🧐 🤓 😎 🥸 🤩 🥳 😏 😒 😞 😔 😟 😕 🙁 ☹️ 😣 😖 😫 😩 🥺 😢 😭 😤 😠 😡 🤬 🤯 😳 🥵 🥶 😱 😨 😰 😥 😓 🤗 🤔 🫣 🤭 🫢 🫠 🤫 🤥 😶 😐 😑 😬 🙄 😯 😮 😲 🥱 😴 🤤 😪 😵 🤐 🥴 🤢 🤮 🤧 😷 🤒 🤕 🤑 🤠 😈 👿 👻 💀 ☠️ 👽 🤖 💩"
        case .people:
            values = "👋 🤚 🖐️ ✋ 🖖 🫱 🫲 🫳 🫴 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤘 🤙 👈 👉 👆 🖕 👇 ☝️ 🫵 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦾 🦿 🦵 🦶 👂 🦻 👃 🧠 🫀 🫁 🦷 👀 👁️ 👅 👄 👶 🧒 👦 👧 🧑 👨 👩 🧓 👴 👵 🧔 👮 👷 💂 🕵️ 👩‍⚕️ 👨‍🎓 👩‍💻 👨‍🚀 🧑‍🍳 👸 🤴 🦸 🦹 🧙 🧚 🧛 🧜 🧝 🧟 🙋 🙆 🙅 🤷 🤦 🙇 🕺 💃 👫 👬 👭 👨‍👩‍👧"
        case .animals:
            values = "🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐻‍❄️ 🐨 🐯 🦁 🐮 🐷 🐽 🐸 🐵 🙈 🙉 🙊 🐒 🐔 🐧 🐦 🐤 🐣 🐥 🦆 🦅 🦉 🦇 🐺 🐗 🐴 🦄 🐝 🪱 🐛 🦋 🐌 🐞 🐜 🪰 🪲 🦟 🦗 🕷️ 🦂 🐢 🐍 🦎 🦖 🦕 🐙 🦑 🦐 🦀 🐠 🐟 🐡 🦈 🐬 🐳 🐋 🦭 🐊 🐅 🐆 🦓 🦍 🦧 🐘 🦛 🦏 🐪 🦒 🦘 🦬 🐄 🐎 🐖 🐏 🐑 🦙 🐐 🦌 🐕 🐩 🐈 🐈‍⬛ 🪶 🦃 🦚 🦜 🦢 🦩 🕊️ 🐇 🦝 🦨 🦡 🦫 🦦 🦥 🐁 🐿️ 🦔 🐾 🐉 🐲"
        case .food:
            values = "🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🫐 🍈 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🍆 🥑 🥦 🥬 🥒 🌶️ 🫑 🌽 🥕 🫒 🧄 🧅 🥔 🍠 🥐 🥯 🍞 🥖 🥨 🧀 🥚 🍳 🧈 🥞 🧇 🥓 🥩 🍗 🍖 🌭 🍔 🍟 🍕 🥪 🥙 🧆 🌮 🌯 🫔 🥗 🥘 🫕 🍝 🍜 🍲 🍛 🍣 🍱 🥟 🍤 🍙 🍚 🍘 🍥 🥠 🥮 🍢 🍡 🍧 🍨 🍦 🥧 🧁 🍰 🎂 🍮 🍭 🍬 🍫 🍿 🍩 🍪 🌰 🥜 🍯 🥛 🍼 ☕️ 🫖 🍵 🧃 🥤 🧋 🍺 🍻 🥂 🍷 🥃 🍸 🍹 🧉 🍾 🧊"
        case .activities:
            values = "⚽️ 🏀 🏈 ⚾️ 🥎 🎾 🏐 🏉 🥏 🎱 🪀 🏓 🏸 🏒 🏑 🥍 🏏 🪃 🥅 ⛳️ 🪁 🏹 🎣 🤿 🥊 🥋 🎽 🛹 🛼 🛷 ⛸️ 🥌 🎿 ⛷️ 🏂 🪂 🏋️ 🤼 🤸 ⛹️ 🤺 🤾 🏌️ 🏇 🧘 🏄 🏊 🤽 🚣 🧗 🚴 🚵 🏆 🥇 🥈 🥉 🎖️ 🏅 🎗️ 🎫 🎟️ 🎪 🤹 🎭 🩰 🎨 🎬 🎤 🎧 🎼 🎹 🥁 🪘 🎷 🎺 🪗 🎸 🪕 🎻 🎲 ♟️ 🎯 🎳 🎮 🕹️ 🎰 🧩 🎉 🎊 🎈 🎁 🎀 🪩"
        case .travel:
            values = "🚗 🚕 🚙 🚌 🚎 🏎️ 🚓 🚑 🚒 🚐 🛻 🚚 🚛 🚜 🏍️ 🛵 🚲 🛴 🚨 🚥 🚦 🛣️ 🛤️ ⛽️ 🚧 ⚓️ 🛟 ⛵️ 🛶 🚤 🛥️ 🛳️ ⛴️ 🚢 ✈️ 🛩️ 🛫 🛬 🪂 💺 🚁 🚀 🛸 🚉 🚆 🚇 🚊 🚝 🚞 🚋 🚃 🚂 🏰 🏯 🏟️ 🎡 🎢 🎠 ⛲️ ⛱️ 🏖️ 🏝️ 🏜️ 🌋 ⛰️ 🏔️ 🗻 🏕️ 🏠 🏡 🏢 🏥 🏦 🏨 🏪 🏫 🏛️ ⛪️ 🕌 🕍 🗼 🗽 🌆 🌇 🌃 🌉 🌌 🌠 🌄 🌅"
        case .objects:
            values = "⌚️ 📱 💻 ⌨️ 🖥️ 🖨️ 🖱️ 💽 💾 💿 📀 🧮 🎥 📷 📸 📹 📼 🔍 🔎 💡 🔦 🕯️ 🪔 📚 📖 📝 ✏️ 🖊️ 🖋️ 📌 📍 📎 🖇️ 📐 📏 ✂️ 🗃️ 🗂️ 📁 📂 🗑️ 🔒 🔓 🔑 🗝️ 🔨 🪓 ⛏️ ⚒️ 🛠️ 🗡️ ⚔️ 💣 🪃 🏹 🛡️ 🔧 🪛 🔩 ⚙️ 🧱 🪨 🪵 🧲 🧰 🪜 🧪 🧬 🔬 🔭 📡 💉 💊 🩹 🩺 🚪 🪑 🛋️ 🛏️ 🪞 🪟 🧸 🪆 🧵 🪡 🧶 👕 👚 👖 🧥 👗 👘 🥻 🩱 👙 🩲 🩳 👔 👟 👞 👠 👢 👑 👒 🎩 🧢 🎓 💄 💍 💎 💰 💵 💳 🪙 📦 📬 📮 📅 🗓️ 📊 📈 📉"
        case .symbols:
            values = "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 🩷 🩵 🩶 💔 ❤️‍🔥 ❤️‍🩹 💕 💞 💓 💗 💖 💘 💝 💟 ☮️ ✝️ ☪️ 🕉️ ☸️ ✡️ 🔯 🕎 ☯️ ☦️ 🛐 ⚛️ 🆔 ⚠️ 🚫 ⛔️ ❌ ⭕️ ✅ ☑️ ✔️ ❗️ ❕ ❓ ❔ ‼️ ⁉️ 💯 🔥 ✨ ⭐️ 🌟 💫 ⚡️ ☄️ 💥 💢 💦 💨 🕳️ 💬 🗯️ 💭 💤 🔔 🔕 🎵 🎶 🔊 🔇 📣 📢 🔁 🔂 ▶️ ⏸️ ⏹️ ⏭️ ⏮️ ⏩ ⏪ ⬆️ ⬇️ ⬅️ ➡️ ↗️ ↘️ ↙️ ↖️ 🔄 ➕ ➖ ➗ ♾️ ™️ ©️ ®️ 🔴 🟠 🟡 🟢 🔵 🟣 ⚫️ ⚪️ 🟤 🟥 🟧 🟨 🟩 🟦 🟪 ⬛️ ⬜️"
        case .flags:
            values = "🏳️ 🏴 🏁 🚩 🏳️‍🌈 🏳️‍⚧️ 🏴‍☠️ 🇺🇸 🇨🇦 🇲🇽 🇧🇷 🇦🇷 🇨🇱 🇨🇴 🇵🇪 🇬🇧 🇮🇪 🇫🇷 🇩🇪 🇪🇸 🇮🇹 🇵🇹 🇳🇱 🇧🇪 🇨🇭 🇸🇪 🇳🇴 🇩🇰 🇫🇮 🇵🇱 🇺🇦 🇬🇷 🇹🇷 🇷🇺 🇨🇳 🇯🇵 🇰🇷 🇮🇳 🇵🇰 🇧🇩 🇳🇵 🇹🇭 🇻🇳 🇵🇭 🇮🇩 🇸🇬 🇲🇾 🇦🇺 🇳🇿 🇿🇦 🇳🇬 🇰🇪 🇪🇬 🇲🇦 🇸🇦 🇦🇪 🇮🇱 🇮🇷 🇮🇶 🇶🇦 🇵🇸"
        }
        return values.split(separator: " ").map(String.init)
    }
}

enum MessageReactionOptions {
    static let emojis = ["👍", "❤️", "😂"]
}

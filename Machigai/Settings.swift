import SwiftUI
import AudioToolbox

final class SettingsStore: ObservableObject {
    @Published var largeText: Bool { didSet { UserDefaults.standard.set(largeText, forKey: "largeText") } }
    @Published var soundOn: Bool { didSet { UserDefaults.standard.set(soundOn, forKey: "soundOn") } }
    @Published var vibrationOn: Bool { didSet { UserDefaults.standard.set(vibrationOn, forKey: "vibrationOn") } }
    @Published var notifyOn: Bool { didSet { UserDefaults.standard.set(notifyOn, forKey: "notifyOn") } }
    @Published var notifyMinutes: Int { didSet { UserDefaults.standard.set(notifyMinutes, forKey: "notifyMinutes") } }

    init() {
        let d = UserDefaults.standard
        largeText = d.bool(forKey: "largeText")
        soundOn = d.bool(forKey: "soundOn")          // default: OFF (public-space consideration)
        vibrationOn = d.object(forKey: "vibrationOn") == nil ? true : d.bool(forKey: "vibrationOn")  // default: ON (stamp feel is core; decided 2026-12-24)
        notifyOn = d.object(forKey: "notifyOn") == nil ? true : d.bool(forKey: "notifyOn")
        notifyMinutes = d.object(forKey: "notifyMinutes") == nil ? 8 * 60 : d.integer(forKey: "notifyMinutes")
    }

    var notifyTimeText: String { String(format: "%d:%02d", notifyMinutes / 60, notifyMinutes % 60) }
}

enum Feedback {
    static func success(_ s: SettingsStore) {
        if s.vibrationOn { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        if s.soundOn { AudioServicesPlaySystemSound(1057) }
    }
    static func soft(_ s: SettingsStore) {
        if s.vibrationOn { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    }
    static func selection(_ s: SettingsStore) {
        if s.vibrationOn { UISelectionFeedbackGenerator().selectionChanged() }
    }
}

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var showTimePicker = false

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("設定").font(.system(size: 26, weight: .heavy)).foregroundStyle(Theme.ink)
                    card {
                        rowDivider {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("文字の大きさ").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.ink)
                                    Text("「大」では問題のマス数が減ります").font(.system(size: 12)).foregroundStyle(Theme.sub)
                                }
                                Spacer()
                                Picker("", selection: $settings.largeText) {
                                    Text("標準").tag(false)
                                    Text("大").tag(true)
                                }
                                .pickerStyle(.segmented).frame(width: 130)
                            }
                        }
                        rowDivider {
                            HStack {
                                Text("音").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.ink)
                                Spacer()
                                Toggle("", isOn: $settings.soundOn).labelsHidden().tint(Theme.ink)
                            }
                        }
                        rowDivider {
                            HStack {
                                Text("振動").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.ink)
                                Spacer()
                                Toggle("", isOn: $settings.vibrationOn).labelsHidden().tint(Theme.ink)
                            }
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("毎朝の通知").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.ink)
                                Text("時刻 \(settings.notifyTimeText)").font(.system(size: 12)).foregroundStyle(Theme.sub)
                            }
                            Spacer()
                            Toggle("", isOn: $settings.notifyOn).labelsHidden().tint(Theme.ink)
                        }
                        .onChange(of: settings.notifyOn) { _, _ in NotificationManager.reschedule(settings: settings) }
                    }
                    if settings.notifyOn {
                        Button { showTimePicker = true } label: {
                            Text("通知の時刻を変更").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.vermillion)
                        }
                    }
                    card {
                        navRow("遊び方・よくある質問") { HowToView() }
                        Divider().background(Theme.border)
                        navRow("プライバシーポリシー") { LegalView(title: "プライバシーポリシー", bodyText: LegalText.privacy) }
                        Divider().background(Theme.border)
                        navRow("利用規約") { LegalView(title: "利用規約", bodyText: LegalText.terms) }
                        Divider().background(Theme.border)
                        Link(destination: URL(string: "https://ryam244.github.io/mainichi-machigai/")!) {
                            HStack {
                                Text("お問い合わせ（公式サイト）").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.ink)
                                Spacer()
                                Image(systemName: "arrow.up.forward.square").foregroundStyle(Theme.sub)
                            }
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                    }
                    Text("毎日間違い探し バージョン 1.0")
                        .font(.system(size: 13)).foregroundStyle(Theme.sub)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 88)
            }
        }
        .navigationBarHidden(true)
        .sheet(isPresented: $showTimePicker) {
            TimePickerSheet().environmentObject(settings)
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.card))
            .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
            .shadow(color: Theme.border.opacity(0.35), radius: 10, y: 4)
    }

    private func rowDivider<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content().padding(.vertical, 14)
            Divider().background(Theme.border)
        }
    }

    private func navRow<Dest: View>(_ title: String, @ViewBuilder dest: () -> Dest) -> some View {
        NavigationLink { dest() } label: {
            HStack {
                Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.sub)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct TimePickerSheet: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        VStack(spacing: 16) {
            Text("通知の時刻").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.ink).padding(.top, 20)
            DatePicker("", selection: $date, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel).labelsHidden()
            Button {
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings.notifyMinutes = (c.hour ?? 8) * 60 + (c.minute ?? 0)
                NotificationManager.reschedule(settings: settings)
                dismiss()
            } label: {
                Text("保存").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ink))
            }
            .padding(.horizontal, 20)
            Spacer()
        }
        .background(Theme.paper)
        .onAppear {
            var c = DateComponents(); c.hour = settings.notifyMinutes / 60; c.minute = settings.notifyMinutes % 60
            date = Calendar.current.date(from: c) ?? Date()
        }
    }
}

struct HowToView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                block("遊び方", "マスの中に、1つだけ違う字が混ざっています。その字をタップしてください。デイリーは毎日5問、難易度が少しずつ上がります。制限時間はありません。")
                block("広告について", "広告はプレイ中・起動直後には出ません。クリア後の画面でも、2回に1回までです。インストールした当日は広告が出ません。")
                block("答えは必ず1つ", "どの問題にも、違う字はちょうど1つだけあります。2つ見つけたと思ったら、よく似た字同士を見比べているサインです。")
                block("記録について", "記録はこの端末の中だけに保存されます。機種変更では引き継がれません。")
                block("ヒントと救済", "ヒントは広告を見ると1セットに1回、範囲を3×3にしぼれます。記録の救済は、1日だけ空いた日にカレンダー画面から記録できます。")
            }
            .padding(20)
        }
        .background(Theme.paper)
        .navigationTitle("遊び方・よくある質問")
        .navigationBarTitleDisplayMode(.inline)
    }
    private func block(_ t: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(t).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
            Text(b).font(.system(size: 14)).foregroundStyle(Theme.ink.opacity(0.85)).lineSpacing(4)
        }
    }
}

struct LegalView: View {
    let title: String
    let bodyText: String
    var body: some View {
        ScrollView {
            Text(bodyText)
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.ink.opacity(0.9))
                .lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        }
        .background(Theme.paper)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum LegalText {
    static let privacy = """
    毎日間違い探し プライバシーポリシー

    合同会社me（以下「当社」）は、本アプリにおける情報の取り扱いについて、以下のとおり定めます。

    1. 端末内に保存される情報
    プレイ記録・設定は、お使いの端末内にのみ保存され、当社のサーバーへ送信されることはありません。

    2. 広告について
    本アプリは Google AdMob を利用して広告を表示します。AdMob は、広告の配信・測定のために広告識別子（IDFA）等の情報を取得する場合があります。トラッキングの許可は、アプリ内の案内からいつでも変更できます（iOS の「設定」→「プライバシーとセキュリティ」→「トラッキング」）。
    Google のポリシー: https://policies.google.com/technologies/ads

    3. アクセス解析について
    本アプリは Firebase Analytics を利用し、アプリの利用状況を匿名の統計情報として計測します。個人を特定する情報は送信されません。

    4. お問い合わせ
    本ポリシーに関するお問い合わせは、アプリ内「設定」→「お問い合わせ」からご連絡ください。

    制定日: 2026年12月24日
    """

    static let terms = """
    毎日間違い探し 利用規約

    第1条（適用）
    本規約は、合同会社me（以下「当社」）が提供するアプリ「毎日間違い探し」（以下「本アプリ」）の利用条件を定めるものです。

    第2条（利用）
    本アプリは無料で利用できます。広告が表示されますが、プレイの進行を広告の視聴が必須とすることはありません（ヒント・救済等の任意機能を除きます）。

    第3条（禁止事項）
    利用者は、本アプリの解析・改変・不正な手段による記録の改ざん等、本アプリの運営を妨げる行為をしてはなりません。

    第4条（免責）
    当社は、本アプリの内容の正確性・完全性を保証しません。本アプリの利用により生じた損害について、当社の故意または重過失による場合を除き、責任を負いません。記録データは端末内に保存され、端末の故障・変更等による消失について当社は責任を負いません。

    第5条（規約の変更）
    当社は、必要に応じて本規約を変更できます。変更後の規約は、本アプリ内または当社ウェブサイトに掲示した時点で効力を生じます。

    制定日: 2026年12月24日
    """
}

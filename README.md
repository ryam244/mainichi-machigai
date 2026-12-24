# 毎日間違い探し (mainichi-machigai)

iOS app: daily spot-the-difference puzzle (kanji/numbers, one different glyph per grid).
Free with ads (AdMob) + Firebase Analytics. SwiftUI, iOS 17+.

- Bundle ID: com.divme.machigai
- Design: 和紙と墨＋判子 (washi paper / ink / vermillion stamp)
- Daily set: 5 questions, pre-generated schedule (Machigai/Resources/daily_schedule.json)
- Pair DB: Machigai/Resources/pairs.json (360 pairs, glyph-validated on-device fonts)

Note: `Machigai/Resources/GoogleService-Info.plist` and the AppIcon PNG are not in this
repository (Firebase config / binary). Place the real plist there before building.
Signing/upload: `upload-testflight.sh` (permanent-certificate SSH route, Mac mini).

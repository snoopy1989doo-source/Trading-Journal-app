# Trading Journal List

แอปบันทึกและวิเคราะห์การเทรด Forex (XM / MT5 / USD) สร้างด้วย **Flutter + Supabase**

## เอกสารหลัก
- Design System: `design-system/MASTER.md`
- Supabase Schema & RLS: `supabase/migrations/20261226000001_initial_schema.sql`
- Cross-User RLS Verification Test: `supabase/tests/rls_isolation_test.sql`

## การตั้งค่า Supabase (ห้าม commit คีย์ลับ)
รันแอปโดยส่ง `--dart-define`:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://jmzdmdvtgsxugncmpjxv.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

หรือสร้างไฟล์ `env.json` (ถูก ignore โดย git แล้ว) แล้วรันด้วย `--dart-define-from-file=env.json`

## Milestones (Phase 1)
- `v0.1.0` — **M1**: ฐานโปรเจกต์ (Flutter + Supabase + Auth + RLS + Design System + Theme/Noto Sans Thai)
- `v0.2.0` — **M2**: โมดูลสถิติ Pure Dart + Unit Tests ครบทุกชุดทดสอบ
- `v0.3.0` — **M3**: บัญชีและการเงิน (Deposit/Withdraw/Transfer, Balance, Net Deposit, อายุพอร์ต)
- `v0.4.0` — **M4**: บันทึกไม้ + เปิดเพิ่ม + ขยับ SL/BE + แบ่งปิด + เป้า TP1-TP3
- `v0.5.0` — **M5**: แท็กความผิดพลาด + ระบบหยุดเทรด (Stop-Trading)
- `v0.6.0` — **M6**: Dashboard + กราฟ 3 โหมด + Weekday Performance + ปฏิทิน
- `v0.7.0` — **M7**: ตั้งค่า + ส่งออก CSV/JSON + ตรวจ UI 360dp / text scale 1.3
- `v1.0.0` — **M8**: ตรวจรับครบทุกเกณฑ์ + Build Android & Web

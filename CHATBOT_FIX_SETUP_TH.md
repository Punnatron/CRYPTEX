# CRYPTEX AI Chatbot Tool Fix — วิธีติดตั้ง

## สิ่งที่แก้ไข

- Q1: แสดงจำนวน KYC แยกตามสถานะ และแนบสถานะ KYC ล่าสุดรายลูกค้าทั้งหมด
- Q2: รองรับการค้นหา Top 5 Customer Risk โดยเรียง `risk_score` จากมากไปน้อย
- Q3: อ่าน Account Asset Balance ได้ถึง 1,000 แถว แล้วรวม Available / Locked / Total Balance แยกตาม Symbol ก่อนส่งคำตอบ
- Q4: รวม Transaction Summary แยกตามสินทรัพย์และประเภทจากผล View ที่อ่านได้ทั้งหมด ไม่ตัดเหลือ 100 แถว
- Q5: สรุป AML Alert แยกตาม Severity และ Alert Status พร้อมแสดงรายละเอียด CRITICAL Alerts
- เพิ่มการแสดง Summary Result และ Additional Details ในหน้า Chat Evidence

การอ่านข้อมูลยังใช้ JWT ของผู้ใช้เดิมเพื่อให้ Supabase RLS ทำงาน ไม่มี Service Role Key และไม่มีการเปลี่ยนตารางหรือข้อมูลใน Database

## วิธีติดตั้ง

1. แตกไฟล์ Patch ZIP ลงในโฟลเดอร์โปรเจกต์ `AIE313_WebApp` ที่ใช้อยู่ แล้วเลือกเขียนทับไฟล์เดิม (Extract/Overwrite) **อย่าแตกทับเป็นโฟลเดอร์โปรเจกต์ใหม่** เพื่อเก็บ `.git` และ `.env.local` เดิมไว้
2. เปิด PowerShell ที่โฟลเดอร์ `AIE313_WebApp` และ Deploy Edge Function ไปยัง Supabase:

```powershell
npx supabase functions deploy cryptex-chat --project-ref ubvgrzdiyyywujwkvhfl
```

ถ้ายังไม่ได้ Login CLI ให้รัน `npx supabase login` ก่อน แล้วจึง Deploy อีกครั้ง
3. Push หน้า Chat ที่แก้ไขแล้วขึ้น GitHub เพื่อให้ Vercel Deploy:

```powershell
git status
git add src/components/Chatbot.jsx src/components/Chatbot.css supabase/functions/cryptex-chat/index.ts
git commit -m "Improve CRYPTEX AI query tools"
git push origin main
```

## ทดสอบหลัง Deploy

ใช้บัญชี ADMIN แล้วถาม Q1–Q5 ตามรายการในบทสนทนาเดิม ตรวจ Tool, View, SQL/View Query และ Raw Result ที่แสดงใน Database Evidence

- Q1 ควรมี Source Rows 38, Summary 3 สถานะ และรายละเอียดรายลูกค้า 38 ราย (จำนวนจริงอาจเปลี่ยนตามข้อมูลปัจจุบัน)
- Q2 ควรเรียก `get_top_customer_risk` จาก `v_customer_risk_summary` และคืน 5 รายการ
- Q3 ควรอ่าน Account Asset Balance ครบ 250 records แล้วสรุป 5 Symbols (หากจำนวนข้อมูลยังเท่าเดิม)
- Q4 ควรอ่านผลจาก `v_daily_transaction_summary` แล้วสรุปตาม Symbol และ Transaction Type
- Q5 ควรสรุป Severity + Alert Status ทุกกลุ่ม และแสดง Critical Alert Details แยกต่างหาก

ไม่ต้องรัน SQL Migration เพิ่มสำหรับ Patch นี้

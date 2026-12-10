# ADR 0018: การผสานรวม OpenUI (thesysdev/openui) เข้ากับเวิร์กโฟลว์การพัฒนาของ water-smart-bill

## Status
Accepted (วันที่ 2026-12-10)

## Context
โปรเจกต์ `water-smart-bill` ประกอบด้วย `frontend-react` (React 18 + TypeScript + Tailwind CSS), `backend-go` (Go Echo Hexagonal + PostgreSQL RLS + Keycloak OIDC), `mobile-flutter` และ LINE LIFF Portal เพื่อรองรับการพัฒนาฟีเจอร์ Dashboard วิเคราะห์การจัดเก็บค่าน้ำ/หนี้ค้างชำระด้วย AI, ผู้ช่วยตอบคำถามลูกบ้าน/เจ้าหน้าที่ และ Interactive Channel Cards อย่างเป็นระบบ จึงต้องการผสานมาตรฐาน **OpenUI (`thesysdev/openui`)** เข้ากับเวิร์กโฟลว์ของโปรเจกต์

## Decision
1. **Adopt OpenUI Skill & CLI (`thesysdev/openui` + `@openuidev/cli`):** ติดตั้งทักษะ `openui` และ `openui` CLI พร้อมกำหนดกฎระดับปฏิบัติการใน `.agents/rules/openui.md`
2. **Multi-Surface Integration (`AGENTS.md`):**
   - **`frontend-react`:** ใช้ `@openuidev/react-lang`, `@openuidev/react-ui` และ `defineDashboard` ร่วมกับ Tailwind Theme เพื่อสร้าง Generative UI และ Live Dashboards จาก Typed Component Contracts
   - **Channels (`@openuidev/channels`):** ใช้สำหรับแจ้งเตือนแบบโต้ตอบได้บนช่องทาง Chat Platforms
   - **`backend-go`:** จัดการ Prompt Contract และ `THESYS_API_KEY` ฝั่ง Server เท่านั้น พร้อมบังคับ Multi-Tenant `org_id` / RLS ในทุก Data Tool
3. **Security Alignment (`Claude-BugHunter`):** ตรวจสอบความเสี่ยงข้ามองค์กร (`hunt-idor`) และความเสี่ยง XSS/Secret Leak (`hunt-xss`, `evidence-hygiene`) ก่อนจบงานทุกครั้ง

## Consequences
- **Positive:** ทีมสามารถต่อยอด Generative UI Dashboard และ AI Assistant สำหรับ อบต. ได้อย่างปลอดภัย ประหยัด Token และคุมหน้าตาตาม Tailwind/shadcn theme
- **Negative:** ต้องเปิดใช้ทักษะ `openui` และปฏิบัติตาม Typed Component Contract เมื่อเพิ่มฟีเจอร์ Generative UI
- **Constraints (สำหรับ AI Agent):**
  - ห้ามใส่ `THESYS_API_KEY` (`sk-th-*`) ลงใน `frontend-react/`, `mobile-flutter/` หรือตัวแปร `VITE_*`
  - ทุก Data Tool ที่ OpenUI Dashboard เรียกใช้ต้องผ่านการกรอง `org_id` และสิทธิ์ RBAC (`RequireRoles`) บน `backend-go` เสมอ

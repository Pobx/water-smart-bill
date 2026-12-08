import { useState, type FormEvent } from 'react'
import { resolveAvatarUrl } from '@/features/billing/utils/waterBillCalculator'
import { ConfirmDialog, NumericInput, SearchableSelect } from '@/shared/ui'
import type { QrPaymentMode } from '@/shared/types/waterSmartBill'
import type { useMasterData } from './useMasterData'

const QR_MODE_OPTIONS: { value: QrPaymentMode; label: string }[] = [
  { value: 'none', label: 'ปิดใช้งาน (ไม่แสดง QR บนใบเสร็จ)' },
  { value: 'promptpay_tag30', label: 'PromptPay Bill Payment (Tag 30 — แนะนำสำหรับ อบต.)' },
  { value: 'promptpay_tag29', label: 'PromptPay ทั่วไป (Tag 29 — เบอร์โทร / Tax ID)' },
  { value: 'bot_bill_payment', label: 'Cross-Bank Bill Payment (รูปแบบ PIOS |BillerID)' },
]

const PREFIX_OPTIONS = [
  { value: 'นาย', label: 'นาย' },
  { value: 'นาง', label: 'นาง' },
  { value: 'นางสาว', label: 'นางสาว' },
]

export type MasterDataScreenProps = ReturnType<typeof useMasterData>

export function MasterDataScreen({
  orgInfo,
  setOrgInfo,
  isSavingOrg,
  masterError,
  masterSuccess,
  handleSaveOrganization,
  zones,
  newZoneMoo,
  setNewZoneMoo,
  newZoneName,
  setNewZoneName,
  newSubzoneName,
  setNewSubzoneName,
  homeowners,
  prefix,
  setPrefix,
  firstName,
  setFirstName,
  lastName,
  setLastName,
  houseNo,
  setHouseNo,
  selectedZoneId,
  setSelectedZoneId,
  phone,
  setPhone,
  setUploadedAvatarDataUrl,
  handleAddVillage,
  handleAddHomeowner,
}: MasterDataScreenProps) {
  const [pendingAction, setPendingAction] = useState<'village' | 'homeowner' | null>(null)
  const qrMode: QrPaymentMode = orgInfo.qr_payment_mode ?? 'none'

  function requestAddVillage(e: FormEvent) {
    e.preventDefault()
    if (!newZoneName.trim()) return
    setPendingAction('village')
  }

  function requestAddHomeowner(e: FormEvent) {
    e.preventDefault()
    if (!firstName.trim() || !houseNo.trim()) return
    setPendingAction('homeowner')
  }

  function confirmPendingAction() {
    const fakeEvent = { preventDefault() {} } as FormEvent
    if (pendingAction === 'village') {
      handleAddVillage(fakeEvent)
    } else if (pendingAction === 'homeowner') {
      handleAddHomeowner(fakeEvent)
    }
    setPendingAction(null)
  }

  return (
    <div className="space-y-6">
      <div className="grid gap-6 lg:grid-cols-12">
        {/* ข้อมูล อบต. และ ตำบล */}
        <div className="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs lg:col-span-5">
          <div className="mb-4 flex items-center justify-between">
            <div>
              <h2 className="text-base font-bold text-slate-900">ข้อมูล อบต. และพื้นที่ตำบล</h2>
              <p className="text-xs text-slate-500">ตาราง organizations, provinces, districts, tambons</p>
            </div>
            <span className="rounded-md bg-slate-100 px-2.5 py-1 font-mono text-xs font-semibold text-slate-700">
              {orgInfo.org_code}
            </span>
          </div>
          <div className="space-y-3 text-sm">
            <div>
              <label className="mb-1 block text-xs font-medium text-slate-500">ชื่อองค์การบริหารส่วนตำบล (อบต.)</label>
              <input
                aria-label="ชื่อ อบต."
                className="w-full rounded-lg border border-slate-200 px-3 py-2 text-sm"
                value={orgInfo.org_name}
                onChange={(e) => setOrgInfo({ ...orgInfo, org_name: e.target.value })}
              />
            </div>
            <div className="grid grid-cols-3 gap-2">
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-500">ตำบล</label>
                <input
                  aria-label="ตำบล"
                  className="w-full rounded-lg border border-slate-200 bg-slate-50 px-3 py-2 text-sm"
                  value={orgInfo.tambon_name}
                  onChange={(e) => setOrgInfo({ ...orgInfo, tambon_name: e.target.value })}
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-500">อำเภอ</label>
                <input
                  className="w-full rounded-lg border border-slate-200 bg-slate-50 px-3 py-2 text-sm"
                  value={orgInfo.district_name}
                  readOnly
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-500">จังหวัด</label>
                <input
                  className="w-full rounded-lg border border-slate-200 bg-slate-50 px-3 py-2 text-sm"
                  value={orgInfo.province_name}
                  readOnly
                />
              </div>
            </div>

            {/* ตั้งค่า QR Code Payment สำหรับใบเสร็จ */}
            <div className="mt-3 space-y-2.5 rounded-xl border border-slate-200 bg-slate-50/70 p-3">
              <div className="text-xs font-bold text-slate-800">
                ตั้งค่า QR Code Payment บนใบแจ้งหนี้ (ถ้าปิดไว้จะไม่แสดง QR)
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-600">รูปแบบ QR ชำระเงิน</label>
                <select
                  aria-label="รูปแบบ QR ชำระเงิน"
                  className="w-full rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 text-xs"
                  value={qrMode}
                  onChange={(e) =>
                    setOrgInfo({ ...orgInfo, qr_payment_mode: e.target.value as QrPaymentMode })
                  }
                >
                  {QR_MODE_OPTIONS.map((opt) => (
                    <option key={opt.value} value={opt.value}>
                      {opt.label}
                    </option>
                  ))}
                </select>
              </div>
              {(qrMode === 'promptpay_tag30' || qrMode === 'bot_bill_payment') && (
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-600">
                    Biller ID (15 หลัก: เลขผู้เสียภาษี 13 หลัก + Suffix 2 หลัก)
                  </label>
                  <input
                    aria-label="Biller ID"
                    placeholder="เช่น 099400035262000"
                    maxLength={15}
                    className="w-full rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 font-mono text-xs"
                    value={orgInfo.qr_biller_id ?? ''}
                    onChange={(e) =>
                      setOrgInfo({ ...orgInfo, qr_biller_id: e.target.value.replace(/\D/g, '') })
                    }
                  />
                </div>
              )}
              {qrMode === 'promptpay_tag29' && (
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-600">
                    PromptPay ID (เบอร์โทร 10 หลัก / Tax ID 13 หลัก)
                  </label>
                  <input
                    aria-label="PromptPay ID"
                    placeholder="เช่น 0812345678"
                    maxLength={15}
                    className="w-full rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 font-mono text-xs"
                    value={orgInfo.qr_promptpay_id ?? ''}
                    onChange={(e) =>
                      setOrgInfo({ ...orgInfo, qr_promptpay_id: e.target.value.replace(/\D/g, '') })
                    }
                  />
                </div>
              )}
              <div className="grid grid-cols-2 gap-2">
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-600">
                    กำหนดชำระ (วันหลังจด)
                  </label>
                  <NumericInput
                    aria-label="กำหนดชำระ"
                    decimalScale={0}
                    className="w-full rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 text-xs"
                    value={orgInfo.payment_due_days ?? 15}
                    onValueChange={(raw) =>
                      setOrgInfo({ ...orgInfo, payment_due_days: raw === '' ? 15 : Number(raw) })
                    }
                  />
                </div>
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-600">
                    URL โลโก้ อบต. (ว่าง = ไม่พิมพ์โลโก้)
                  </label>
                  <input
                    aria-label="URL โลโก้ อบต."
                    placeholder="/uploads/logo.png"
                    className="w-full rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 text-xs"
                    value={orgInfo.org_logo_img ?? ''}
                    onChange={(e) => setOrgInfo({ ...orgInfo, org_logo_img: e.target.value })}
                  />
                </div>
              </div>
            </div>

            {masterError && (
              <div
                role="alert"
                className="rounded-lg border border-rose-200 bg-rose-50 px-3 py-2 text-xs font-medium text-rose-700"
              >
                ⚠️ {masterError}
              </div>
            )}
            {masterSuccess && (
              <div
                role="status"
                className="rounded-lg border border-emerald-200 bg-emerald-50 px-3 py-2 text-xs font-medium text-emerald-700"
              >
                ✅ {masterSuccess}
              </div>
            )}

            <button
              type="button"
              disabled={isSavingOrg}
              onClick={() => void handleSaveOrganization()}
              className="w-full rounded-lg bg-slate-900 px-4 py-2 text-xs font-bold text-white shadow-xs hover:bg-slate-800 disabled:cursor-not-allowed disabled:opacity-60"
            >
              {isSavingOrg ? 'กำลังบันทึกข้อมูล อบต....' : '💾 บันทึกข้อมูล อบต.'}
            </button>
          </div>

          {/* เพิ่มหมู่บ้าน (Zones / Subzones) */}
          <form onSubmit={requestAddVillage} className="mt-5 border-t border-slate-100 pt-4">
            <h3 className="mb-2 text-sm font-bold text-slate-900">จัดการหมู่บ้าน (Zones) & สายจดมิเตอร์</h3>
            <div className="grid grid-cols-3 gap-2">
              <input
                placeholder="หมู่ที่"
                className="rounded-lg border border-slate-200 px-3 py-1.5 text-sm"
                value={newZoneMoo}
                onChange={(e) => setNewZoneMoo(e.target.value)}
              />
              <input
                placeholder="ชื่อหมู่บ้าน (เช่น บ้านดอน)"
                className="col-span-2 rounded-lg border border-slate-200 px-3 py-1.5 text-sm"
                value={newZoneName}
                onChange={(e) => setNewZoneName(e.target.value)}
              />
            </div>
            <div className="mt-2 flex gap-2">
              <input
                placeholder="สายจดมิเตอร์ / คุ้ม"
                className="flex-1 rounded-lg border border-slate-200 px-3 py-1.5 text-sm"
                value={newSubzoneName}
                onChange={(e) => setNewSubzoneName(e.target.value)}
              />
              <button
                type="submit"
                className="rounded-lg bg-slate-900 px-3.5 py-1.5 text-xs font-semibold text-white hover:bg-slate-800"
              >
                + เพิ่มหมู่บ้าน
              </button>
            </div>
            <ul className="mt-3 space-y-1.5 text-xs text-slate-600">
              {zones.map((z) => (
                <li key={z.id} className="flex items-center justify-between rounded-lg bg-slate-50 px-3 py-1.5">
                  <span className="font-medium text-slate-800">{z.zone_name}</span>
                  <span className="text-slate-500">{z.subzone_name}</span>
                </li>
              ))}
            </ul>
          </form>
        </div>

        {/* ฟอร์มบันทึกบ้านเลขที่และเจ้าของบ้าน + Avatar Upload & Default Avatar */}
        <div className="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs lg:col-span-7">
          <div className="mb-4 flex items-center justify-between">
            <div>
              <h2 className="text-base font-bold text-slate-900">
                บันทึกบ้านเลขที่และเจ้าของบ้าน (พร้อมรูป Avatar)
              </h2>
              <p className="text-xs text-slate-500">
                หากไม่อัปโหลดรูป ระบบจะสร้างรูป Default Avatar อัตโนมัติ (`resolveAvatarUrl`)
              </p>
            </div>
          </div>

          <form onSubmit={requestAddHomeowner} className="grid gap-3 sm:grid-cols-3">
            <div>
              <label className="mb-1 block text-xs font-medium text-slate-600">คำนำหน้า</label>
              <SearchableSelect
                ariaLabel="คำนำหน้า"
                options={PREFIX_OPTIONS}
                value={prefix}
                onChange={(val) => setPrefix(val)}
              />
            </div>
            <div>
              <label htmlFor="owner-firstname" className="mb-1 block text-xs font-medium text-slate-600">
                ชื่อเจ้าของบ้าน
              </label>
              <input
                id="owner-firstname"
                aria-label="ชื่อเจ้าของบ้าน"
                placeholder="เช่น วิภา"
                className="w-full rounded-lg border border-slate-200 px-3 py-2 text-sm"
                value={firstName}
                onChange={(e) => setFirstName(e.target.value)}
              />
            </div>
            <div>
              <label htmlFor="owner-lastname" className="mb-1 block text-xs font-medium text-slate-600">
                นามสกุลเจ้าของบ้าน
              </label>
              <input
                id="owner-lastname"
                aria-label="นามสกุลเจ้าของบ้าน"
                placeholder="เช่น สุขใจ"
                className="w-full rounded-lg border border-slate-200 px-3 py-2 text-sm"
                value={lastName}
                onChange={(e) => setLastName(e.target.value)}
              />
            </div>
            <div>
              <label htmlFor="owner-houseno" className="mb-1 block text-xs font-medium text-slate-600">
                บ้านเลขที่
              </label>
              <input
                id="owner-houseno"
                aria-label="บ้านเลขที่"
                placeholder="เช่น 309/2"
                className="w-full rounded-lg border border-slate-200 px-3 py-2 text-sm"
                value={houseNo}
                onChange={(e) => setHouseNo(e.target.value)}
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-medium text-slate-600">หมู่บ้าน</label>
              <SearchableSelect
                ariaLabel="หมู่บ้าน"
                options={zones.map((z) => ({
                  value: z.id,
                  label: z.zone_name,
                }))}
                value={selectedZoneId}
                onChange={(val) => setSelectedZoneId(val)}
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-medium text-slate-600">เบอร์โทรศัพท์</label>
              <input
                placeholder="08x-xxx-xxxx"
                className="w-full rounded-lg border border-slate-200 px-3 py-2 text-sm"
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
              />
            </div>
            <div className="sm:col-span-2">
              <label className="mb-1 block text-xs font-medium text-slate-600">
                อัปโหลดรูป Avatar (ตัวเลือก — ถ้าเว้นว่างจะใช้ Default Avatar)
              </label>
              <input
                type="file"
                accept="image/*"
                onChange={(e) => {
                  const file = e.target.files?.[0]
                  if (file) {
                    const reader = new FileReader()
                    reader.onload = () => setUploadedAvatarDataUrl(String(reader.result || ''))
                    reader.readAsDataURL(file)
                  }
                }}
                className="w-full rounded-lg border border-slate-200 px-3 py-1.5 text-xs text-slate-600"
              />
            </div>
            <div className="flex items-end">
              <button
                type="submit"
                className="w-full rounded-lg bg-sky-600 px-4 py-2 text-xs font-semibold text-white shadow-2xs hover:bg-sky-700"
              >
                บันทึกเจ้าของบ้าน
              </button>
            </div>
          </form>

          {/* ตารางรายชื่อเจ้าของบ้าน (แสดงเฉพาะ Desktop: md ขึ้นไป) */}
          <div className="mt-6 hidden md:block overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead className="border-b border-slate-200 bg-slate-50 text-xs font-semibold text-slate-500">
                <tr>
                  <th className="px-3 py-2.5">Avatar</th>
                  <th className="px-3 py-2.5">ชื่อ-นามสกุลเจ้าของบ้าน</th>
                  <th className="px-3 py-2.5">บ้านเลขที่</th>
                  <th className="px-3 py-2.5">หมู่บ้าน / ตำบล</th>
                  <th className="px-3 py-2.5">สถานะรูป</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {homeowners.map((h) => (
                  <tr key={h.id}>
                    <td className="px-3 py-2.5">
                      <img
                        src={h.avatar_url || resolveAvatarUrl(h.image, h.firstname, h.lastname)}
                        alt={`Avatar ${h.firstname} ${h.lastname}`}
                        className="h-9 w-9 rounded-full border border-slate-200 object-cover"
                      />
                    </td>
                    <td className="px-3 py-2.5 font-semibold text-slate-900">
                      {h.prefix}
                      {h.firstname} {h.lastname}
                    </td>
                    <td className="px-3 py-2.5 font-mono font-semibold text-sky-700">{h.house_no}</td>
                    <td className="px-3 py-2.5 text-xs text-slate-600">
                      {h.zone_name} • ต.{h.tambon_name}
                    </td>
                    <td className="px-3 py-2.5">
                      <span className="rounded-md bg-slate-100 px-2 py-0.5 text-[11px] font-medium text-slate-700">
                        {h.image ? 'Uploaded Photo' : 'Default Avatar'}
                      </span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          {/* รายการเจ้าของบ้านแบบการ์ด (แสดงเฉพาะ Mobile: เล็กกว่า md) */}
          <div className="mt-4 block md:hidden space-y-3">
            {homeowners.map((h) => (
              <div
                key={h.id}
                className="rounded-xl border border-slate-200 bg-white p-3.5 shadow-2xs space-y-2.5"
              >
                <div className="flex items-center gap-3">
                  <img
                    src={h.avatar_url || resolveAvatarUrl(h.image, h.firstname, h.lastname)}
                    alt={`Avatar ${h.firstname} ${h.lastname}`}
                    className="h-11 w-11 shrink-0 rounded-full border border-slate-200 object-cover"
                  />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center justify-between gap-1">
                      <h4 className="font-semibold text-slate-900 truncate text-sm">
                        {h.prefix}{h.firstname} {h.lastname}
                      </h4>
                      <span className="shrink-0 rounded-md bg-sky-50 px-2 py-0.5 font-mono text-xs font-bold text-sky-700 border border-sky-100">
                        {h.house_no}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 mt-0.5 truncate">
                      {h.zone_name} • ต.{h.tambon_name}
                    </p>
                  </div>
                </div>
                <div className="flex items-center justify-between border-t border-slate-100 pt-2 text-[11px]">
                  <span className="text-slate-400">สถานะรูปภาพ</span>
                  <span className="rounded-md bg-slate-100 px-2 py-0.5 font-medium text-slate-700">
                    {h.image ? 'Uploaded Photo' : 'Default Avatar'}
                  </span>
                </div>
              </div>
            ))}
          </div>
        </div>
      </div>

      <ConfirmDialog
        open={pendingAction !== null}
        title={pendingAction === 'village' ? 'ยืนยันการบันทึกหมู่บ้าน' : 'ยืนยันการบันทึกเจ้าของบ้าน'}
        description={
          pendingAction === 'village'
            ? `ต้องการเพิ่มหมู่บ้าน "${newZoneName}" (${newSubzoneName || 'สายจดเริ่มต้น'}) ใช่หรือไม่?`
            : `ต้องการบันทึกข้อมูลเจ้าของบ้าน "${prefix}${firstName} ${lastName}" บ้านเลขที่ ${houseNo} ใช่หรือไม่?`
        }
        confirmLabel="ยืนยันบันทึก"
        onConfirm={confirmPendingAction}
        onCancel={() => setPendingAction(null)}
      />
    </div>
  )
}

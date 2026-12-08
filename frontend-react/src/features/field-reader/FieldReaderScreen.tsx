import { formatThermalReceiptText, printViaWebBluetooth } from '@/features/printer/escpos'
import { NumericInput, SearchableSelect } from '@/shared/ui'
import type { WaterMeterItem } from '@/shared/types/waterSmartBill'
import { MeterSearchCombobox } from './MeterSearchCombobox'
import type { useFieldReader } from './useFieldReader'

export interface FieldReaderScreenProps extends ReturnType<typeof useFieldReader> {
  meters: WaterMeterItem[]
  periods: string[]
}

export function FieldReaderScreen({
  meters,
  periods,
  isOfflineMode,
  setIsOfflineMode,
  routes,
  selectedRouteId,
  setSelectedRouteId,
  filteredMeters,
  selectedMeterId,
  setSelectedMeterId,
  selectedPeriod,
  setSelectedPeriod,
  readingTab,
  setReadingTab,
  editingInvoice,
  isCurrentPeriodEditable,
  recordedReadings,
  pendingReadings,
  effectiveLastMeter,
  currentReadingStr,
  setCurrentReadingStr,
  ocrHintInput,
  setOcrHintInput,
  ocrStatusMsg,
  offlineQueue,
  isSubmitting,
  readingError,
  activeThermalBill,
  setActiveThermalBill,
  bluetoothPrintStatus,
  setBluetoothPrintStatus,
  liveBreakdown,
  pendingSyncCount,
  isCameraOpen,
  cameraError,
  capturedPhotoUrl,
  videoRef,
  canvasRef,
  handleOpenCamera,
  handleCloseCamera,
  handleCaptureFromCamera,
  handleUploadMeterPhoto,
  handleClearCapturedPhoto,
  handleRunOcrScan,
  handleStartEditReading,
  handleCancelEditReading,
  handleSelectPendingMeter,
  handleRecordReadingAndOpenBluetooth,
  handleSyncOfflineQueue,
}: FieldReaderScreenProps) {
  return (
    <>
      <div className="grid gap-6 lg:grid-cols-12">
        <div className="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs lg:col-span-7">
          <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
            <div>
              <h2 className="text-base font-bold text-slate-900">
                บันทึกเลขมิเตอร์น้ำ (Offline-First) + AI OCR + พิมพ์บิล Bluetooth
              </h2>
              <p className="text-xs text-slate-500">
                รองรับการเดินจดในพื้นที่อับสัญญาณ คำนวณค่าน้ำทันที และพิมพ์ผ่าน Web Bluetooth ESC/POS
              </p>
            </div>
            <button
              type="button"
              onClick={() => setIsOfflineMode(!isOfflineMode)}
              className="rounded-lg border border-slate-200 px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50"
            >
              สลับโหมด: {isOfflineMode ? 'กำลังทำงาน Offline' : 'กำลังทำงาน Online'}
            </button>
          </div>

          {/* กล่องถ่ายรูปมิเตอร์และสแกนตัวเลขด้วย AI OCR */}
          <div className="mb-5 rounded-xl border border-sky-200 bg-sky-50/50 p-4">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div>
                <div className="text-xs font-bold uppercase tracking-wider text-sky-700">
                  Optional AI / Hybrid OCR Meter Scanner
                </div>
                <p className="text-xs text-slate-600">
                  เปิดกล้องถ่ายรูปหน้าปัดมิเตอร์น้ำหรืออัปโหลดรูปเพื่ออ่านค่าหน่วยมิเตอร์อัตโนมัติ (ตรวจสอบและแก้ไขได้เสมอ)
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                {!isCameraOpen ? (
                  <button
                    key="open-camera-btn"
                    type="button"
                    onClick={() => {
                      void handleOpenCamera()
                    }}
                    className="rounded-lg bg-sky-600 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs hover:bg-sky-700"
                  >
                    📷 เปิดกล้องสแกนมิเตอร์ (Camera OCR)
                  </button>
                ) : (
                  <button
                    key="close-camera-btn"
                    type="button"
                    onClick={handleCloseCamera}
                    className="rounded-lg bg-rose-600 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs hover:bg-rose-700"
                  >
                    ✖️ ปิดกล้อง
                  </button>
                )}

                <label className="cursor-pointer rounded-lg border border-sky-300 bg-white px-3 py-2 text-xs font-semibold text-sky-700 shadow-2xs hover:bg-sky-50">
                  📁 อัปโหลดรูป / กล้องมือถือ
                  <input
                    type="file"
                    accept="image/jpeg,image/png,image/webp"
                    capture="environment"
                    aria-label="อัปโหลดรูปหน้าปัดมิเตอร์"
                    className="sr-only"
                    onChange={(e) => {
                      const file = e.target.files?.[0]
                      if (file) {
                        handleUploadMeterPhoto(file)
                        e.target.value = ''
                      }
                    }}
                  />
                </label>

                <button
                  type="button"
                  onClick={handleRunOcrScan}
                  className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-xs font-semibold text-slate-700 shadow-2xs hover:bg-slate-50"
                >
                  ✨ AI OCR อ่านเลขมิเตอร์จากรูป
                </button>
              </div>
            </div>

            {cameraError && (
              <div
                role="alert"
                className="mt-3 rounded-lg border border-rose-200 bg-rose-50 px-3 py-2 text-xs font-medium text-rose-700"
              >
                ⚠️ {cameraError}
              </div>
            )}

            {/* Live Camera Viewfinder */}
            {isCameraOpen && (
              <div className="mt-3 overflow-hidden rounded-xl border border-sky-300 bg-slate-950">
                <div className="relative aspect-video w-full overflow-hidden">
                  <video
                    ref={videoRef}
                    autoPlay
                    playsInline
                    muted
                    aria-label="กล้องสแกนมิเตอร์น้ำ"
                    className="h-full w-full object-cover"
                  />
                  {/* Aiming Reticle Overlay */}
                  <div className="pointer-events-none absolute inset-0 flex flex-col items-center justify-center">
                    <div className="h-20 w-64 rounded-lg border-2 border-dashed border-sky-400 bg-sky-500/10 shadow-inner" />
                    <span className="mt-2 rounded-full bg-slate-900/75 px-3 py-0.5 text-[11px] font-medium text-white">
                      วางตัวเลขหน้าปัดมิเตอร์ให้อยู่ในกรอบ
                    </span>
                  </div>
                </div>
                <div className="flex flex-col gap-2 bg-slate-900 px-3 py-2.5 sm:flex-row sm:items-center sm:justify-between">
                  <span className="text-[11px] text-slate-300">
                    กล้องพร้อมใช้งาน • กดถ่ายภาพเพื่อสแกนตัวเลข OCR
                  </span>
                  <div className="flex flex-wrap gap-2">
                    <button
                      type="button"
                      onClick={handleCaptureFromCamera}
                      className="whitespace-nowrap rounded-lg bg-emerald-500 px-4 py-1.5 text-xs font-bold text-white shadow-xs hover:bg-emerald-600"
                    >
                      📸 ถ่ายภาพและอ่านเลข OCR
                    </button>
                    <button
                      type="button"
                      onClick={handleCloseCamera}
                      className="whitespace-nowrap rounded-lg bg-slate-700 px-3 py-1.5 text-xs font-semibold text-slate-200 hover:bg-slate-600"
                    >
                      ยกเลิก
                    </button>
                  </div>
                </div>
              </div>
            )}

            <canvas ref={canvasRef} className="hidden" />

            {/* Captured / Uploaded Photo Thumbnail Preview */}
            {capturedPhotoUrl && (
              <div className="mt-3 flex items-center gap-3 rounded-lg border border-sky-200 bg-white p-2.5">
                <img
                  src={capturedPhotoUrl}
                  alt="ภาพหน้าปัดมิเตอร์ที่ถ่าย"
                  className="h-16 w-24 rounded-md border border-slate-200 object-cover"
                />
                <div className="min-w-0 flex-1">
                  <div className="text-xs font-bold text-slate-800">ภาพหน้าปัดมิเตอร์พร้อมแนบบิล</div>
                  <div className="text-[11px] text-emerald-700">
                    ✓ แนบเป็นหลักฐานการจดมิเตอร์อัตโนมัติ (reading_photo_url)
                  </div>
                </div>
                <button
                  type="button"
                  onClick={handleClearCapturedPhoto}
                  className="rounded-md border border-slate-200 px-2.5 py-1 text-[11px] font-semibold text-slate-600 hover:bg-slate-50"
                >
                  ลบรูป
                </button>
              </div>
            )}

            <div className="mt-3 grid gap-2 sm:grid-cols-2">
              <input
                aria-label="OCR Image Text Hint"
                placeholder="ภาพจำลองหน้าปัดมิเตอร์ เช่น METER_00142"
                className="rounded-lg border border-slate-200 bg-white px-3 py-1.5 font-mono text-xs"
                value={ocrHintInput}
                onChange={(e) => setOcrHintInput(e.target.value)}
              />
              {ocrStatusMsg && (
                <div className="flex items-center text-xs font-semibold text-sky-800">{ocrStatusMsg}</div>
              )}
            </div>
          </div>

          <form onSubmit={handleRecordReadingAndOpenBluetooth} className="space-y-4">
            {editingInvoice && (
              <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-amber-300 bg-amber-50 px-3.5 py-2.5 text-xs text-amber-900">
                <div>
                  <span className="font-bold">✏️ โหมดแก้ไขข้อมูลการจดมิเตอร์งวดปัจจุบัน</span> —{' '}
                  <span className="font-mono font-semibold">{editingInvoice.meternumber}</span> (
                  {editingInvoice.inv_no})
                </div>
                <button
                  type="button"
                  onClick={handleCancelEditReading}
                  className="rounded-lg border border-amber-300 bg-white px-2.5 py-1 text-[11px] font-semibold text-amber-800 hover:bg-amber-100"
                >
                  ยกเลิกการแก้ไข
                </button>
              </div>
            )}

            {/* สายจดมิเตอร์ (Route Filter) + Searchable Meter Combobox */}
            <div className="space-y-3">
              <div>
                <label
                  htmlFor="meter-route-filter"
                  className="mb-1 block text-xs font-medium text-slate-600"
                >
                  สายจดมิเตอร์ (Route Filter)
                </label>
                <select
                  id="meter-route-filter"
                  aria-label="สายจดมิเตอร์"
                  value={selectedRouteId === null ? '' : String(selectedRouteId)}
                  onChange={(e) => {
                    const val = e.target.value
                    setSelectedRouteId(val === '' ? null : Number(val))
                  }}
                  className="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-slate-700 focus:border-sky-400 focus:outline-none"
                >
                  <option value="">ทุกสายจดมิเตอร์ (ทั้งหมด {meters.length} มิเตอร์)</option>
                  {routes.map((route) => (
                    <option key={route.id} value={String(route.id)}>
                      {route.name}
                    </option>
                  ))}
                </select>
              </div>

              <div>
                <label className="mb-1 block text-xs font-medium text-slate-600">
                  เลือกมิเตอร์น้ำ / บ้านเลขที่ ({filteredMeters.length} รายการ)
                </label>
                <MeterSearchCombobox
                  ariaLabel="เลือกมิเตอร์น้ำ / บ้านเลขที่"
                  meters={filteredMeters}
                  selectedMeterId={selectedMeterId}
                  onSelect={(meterId) => setSelectedMeterId(meterId)}
                />
              </div>
            </div>

            <div className="grid gap-3 sm:grid-cols-2">
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-600">ประจำงวดบิล</label>
                <SearchableSelect
                  ariaLabel="ประจำงวดบิล"
                  options={periods.map((p) => ({
                    value: p,
                    label: p,
                  }))}
                  value={selectedPeriod}
                  onChange={(val) => setSelectedPeriod(val)}
                />
              </div>
              <div>
                <label htmlFor="current-reading-input" className="mb-1 block text-xs font-medium text-slate-600">
                  เลขมิเตอร์ครั้งนี้
                </label>
                <NumericInput
                  id="current-reading-input"
                  aria-label="เลขมิเตอร์ครั้งนี้"
                  className="w-full rounded-lg border border-sky-300 bg-white px-3 py-2 font-mono text-base font-bold text-slate-900"
                  value={currentReadingStr}
                  decimalScale={2}
                  onValueChange={(raw) => setCurrentReadingStr(raw)}
                />
              </div>
            </div>

            {/* Live Calculation Card */}
            <div className="rounded-xl border border-slate-200 bg-slate-50 p-4">
              <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
                <div>
                  <div className="text-[11px] text-slate-500">เลขมิเตอร์ครั้งก่อน</div>
                  <div className="font-mono text-base font-bold">{effectiveLastMeter} m³</div>
                </div>
                <div>
                  <div className="text-[11px] text-slate-500">หน่วยน้ำที่ใช้</div>
                  <div className="font-mono text-base font-bold text-sky-700">{liveBreakdown.units_used} m³</div>
                </div>
                <div>
                  <div className="text-[11px] text-slate-500">ค่าน้ำตามขั้นบันได</div>
                  <div className="font-mono text-base font-bold">{liveBreakdown.water_charge.toFixed(2)} ฿</div>
                </div>
                <div>
                  <div className="text-[11px] text-slate-500">ค่ารักษามิเตอร์ + VAT</div>
                  <div className="font-mono text-base font-bold">
                    {(liveBreakdown.reserve_fee + liveBreakdown.vat_amount).toFixed(2)} ฿
                  </div>
                </div>
                <div>
                  <div className="text-[11px] font-semibold text-emerald-700">รวมสุทธิที่ต้องชำระ</div>
                  <div className="font-mono text-lg font-extrabold text-emerald-700">
                    {liveBreakdown.total_payable.toFixed(2)} ฿
                  </div>
                </div>
              </div>
            </div>

            {readingError && (
              <div
                role="alert"
                className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm font-medium text-rose-700"
              >
                ⚠️ {readingError}
              </div>
            )}

            <button
              type="submit"
              disabled={isSubmitting}
              className="w-full rounded-xl bg-slate-900 px-5 py-3 text-sm font-bold text-white shadow-sm hover:bg-slate-800 disabled:cursor-not-allowed disabled:opacity-60"
            >
              {isSubmitting
                ? 'กำลังบันทึกข้อมูล...'
                : editingInvoice
                  ? '💾 บันทึกการแก้ไขมิเตอร์ & พิมพ์บิลใหม่ (ESC/POS)'
                  : '🖨️ บันทึกมิเตอร์ & พิมพ์บิล Bluetooth (ESC/POS)'}
            </button>
          </form>
        </div>

        {/* คอลัมน์ขวา: แท็บสถานะการจดมิเตอร์ (บันทึกแล้ว / ยังไม่บันทึก) + คิว Offline-First Sync */}
        <div className="space-y-6 lg:col-span-5">
          {/* แท็บ บันทึกแล้ว / ยังไม่บันทึก ประจำงวด */}
          <div className="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs">
            <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
              <div>
                <h2 className="text-base font-bold text-slate-900">
                  สถานะการจดมิเตอร์ งวด {selectedPeriod}
                </h2>
                <p className="text-xs text-slate-500">
                  {isCurrentPeriodEditable
                    ? 'งวดปัจจุบัน (สามารถแก้ไขรายการที่บันทึกแล้วได้ก่อนปิดงวด)'
                    : 'งวดที่ผ่านมาแล้ว (ดูประวัติเท่านั้น ไม่สามารถแก้ไขได้)'}
                </p>
              </div>
            </div>

            <div
              role="tablist"
              aria-label="สถานะการจดมิเตอร์"
              className="mb-4 grid grid-cols-2 gap-2 rounded-xl bg-slate-100 p-1"
            >
              <button
                type="button"
                role="tab"
                aria-selected={readingTab === 'recorded'}
                onClick={() => setReadingTab('recorded')}
                className={`rounded-lg px-3 py-2 text-xs font-bold transition ${
                  readingTab === 'recorded'
                    ? 'bg-white text-emerald-700 shadow-2xs ring-1 ring-emerald-200'
                    : 'text-slate-600 hover:text-slate-900'
                }`}
              >
                🟢 บันทึกแล้ว ({recordedReadings.length})
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={readingTab === 'pending'}
                onClick={() => setReadingTab('pending')}
                className={`rounded-lg px-3 py-2 text-xs font-bold transition ${
                  readingTab === 'pending'
                    ? 'bg-white text-rose-700 shadow-2xs ring-1 ring-rose-200'
                    : 'text-slate-600 hover:text-slate-900'
                }`}
              >
                🔴 ยังไม่บันทึก ({pendingReadings.length})
              </button>
            </div>

            {readingTab === 'recorded' ? (
              recordedReadings.length === 0 ? (
                <p className="rounded-xl border border-dashed border-slate-200 p-5 text-center text-xs text-slate-500">
                  ยังไม่มีรายการมิเตอร์ที่บันทึกแล้วในงวด {selectedPeriod}
                </p>
              ) : (
                <div className="space-y-2.5">
                  {recordedReadings.map((inv) => {
                    const canEdit = isCurrentPeriodEditable && inv.status !== 'paid'
                    return (
                      <div
                        key={inv.id}
                        className="flex items-center justify-between gap-2 rounded-xl border border-emerald-100 bg-emerald-50/40 p-3 text-xs"
                      >
                        <div className="min-w-0">
                          <div className="font-mono font-bold text-slate-900">
                            {inv.meternumber} • บ้านเลขที่ {inv.house_no}
                          </div>
                          <div className="truncate text-slate-600">
                            {inv.homeowner_name} ({inv.lastmeter} → {inv.currentmeter} m³ •{' '}
                            {inv.totalpaid.toFixed(2)} ฿)
                          </div>
                        </div>
                        <div className="flex shrink-0 items-center gap-1.5">
                          {canEdit ? (
                            <button
                              type="button"
                              onClick={() => handleStartEditReading(inv)}
                              className="rounded-lg border border-amber-300 bg-amber-50 px-2.5 py-1 text-[11px] font-bold text-amber-800 hover:bg-amber-100"
                            >
                              ✏️ แก้ไข
                            </button>
                          ) : (
                            <span className="rounded-md bg-slate-100 px-2 py-0.5 text-[10px] font-semibold text-slate-500">
                              {inv.status === 'paid' ? 'ชำระแล้ว' : 'ปิดงวดแล้ว'}
                            </span>
                          )}
                        </div>
                      </div>
                    )
                  })}
                </div>
              )
            ) : pendingReadings.length === 0 ? (
              <p className="rounded-xl border border-dashed border-emerald-200 bg-emerald-50/40 p-5 text-center text-xs font-medium text-emerald-700">
                🎉 บันทึกมิเตอร์ครบทุกหลังคาเรือนในงวด {selectedPeriod} แล้ว
              </p>
            ) : (
              <div className="space-y-2.5">
                {pendingReadings.map((meter) => (
                  <div
                    key={meter.meter_id}
                    className="flex items-center justify-between gap-2 rounded-xl border border-rose-100 bg-rose-50/40 p-3 text-xs"
                  >
                    <div className="min-w-0">
                      <div className="font-mono font-bold text-slate-900">
                        {meter.meternumber} • บ้านเลขที่ {meter.house_no}
                      </div>
                      <div className="truncate text-slate-600">
                        {meter.homeowner_name} • ครั้งก่อน {meter.last_meter_recording} m³
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => handleSelectPendingMeter(meter)}
                      className="shrink-0 rounded-lg border border-sky-300 bg-white px-2.5 py-1 text-[11px] font-bold text-sky-700 hover:bg-sky-50"
                    >
                      เลือกจด
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* คิว Offline-First Sync */}
          <div className="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs">
          <div className="mb-4 flex items-center justify-between">
            <div>
              <h2 className="text-base font-bold text-slate-900">คิวซิงค์ข้อมูล Offline-First</h2>
              <p className="text-xs text-slate-500">เก็บลงเครื่องด้วย Idempotency-Key (`client_reading_id`)</p>
            </div>
            <button
              type="button"
              onClick={handleSyncOfflineQueue}
              className="rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-emerald-700"
            >
              🔄 Sync ข้อมูลขึ้น Server ({pendingSyncCount})
            </button>
          </div>

          {offlineQueue.length === 0 ? (
            <p className="rounded-xl border border-dashed border-slate-200 p-6 text-center text-xs text-slate-500">
              ยังไม่มีรายการบันทึกมิเตอร์ในคิว Offline
            </p>
          ) : (
            <div className="space-y-2.5">
              {offlineQueue.map((item) => (
                <div
                  key={item.client_reading_id}
                  className="flex items-center justify-between rounded-xl border border-slate-200 p-3 text-xs"
                >
                  <div>
                    <div className="font-mono font-bold text-slate-900">
                      {item.meternumber} • {item.inv_no}
                    </div>
                    <div className="text-slate-500">
                      {item.homeowner_name} ({item.last_meter} → {item.current_meter} m³ ={' '}
                      {item.totalpaid.toFixed(2)} ฿)
                    </div>
                  </div>
                  <span
                    className={`rounded-md px-2 py-0.5 font-semibold ${
                      item.sync_status === 'synced'
                        ? 'bg-emerald-50 text-emerald-700'
                        : 'bg-amber-50 text-amber-700'
                    }`}
                  >
                    {item.sync_status === 'synced' ? 'Synced' : 'Pending Offline'}
                  </span>
                </div>
              ))}
            </div>
          )}
          </div>
        </div>
      </div>

      {/* Modal พิมพ์ใบแจ้งหนี้ผ่านเครื่องพิมพ์ Bluetooth (ESC/POS 58mm/80mm) */}
      {activeThermalBill && (
        <div
          role="dialog"
          aria-label="Bluetooth ESC/POS Receipt"
          className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/60 p-4"
        >
          <div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-5 shadow-2xl">
            <div className="mb-3 flex items-center justify-between">
              <h3 className="text-sm font-bold text-slate-900">
                🖨️ พิมพ์บิลค่าน้ำผ่านเครื่องพิมพ์ Bluetooth (ESC/POS 58mm)
              </h3>
              <button
                type="button"
                onClick={() => setActiveThermalBill(null)}
                className="text-xs font-semibold text-slate-500 hover:text-slate-800"
              >
                ปิดหน้าต่าง
              </button>
            </div>

            <pre className="overflow-x-auto rounded-xl border border-slate-200 bg-slate-50 p-3.5 font-mono text-xs leading-relaxed text-slate-800">
              {formatThermalReceiptText(activeThermalBill)}
            </pre>

            {bluetoothPrintStatus && (
              <div className="mt-2.5 rounded-lg bg-emerald-50 px-3 py-2 text-xs font-semibold text-emerald-700">
                {bluetoothPrintStatus}
              </div>
            )}

            <div className="mt-4 flex gap-2">
              <button
                type="button"
                onClick={async () => {
                  const res = await printViaWebBluetooth(activeThermalBill)
                  setBluetoothPrintStatus(
                    `ส่งชุดคำสั่ง ESC/POS (${res.bytesSent} bytes) ไปยังเครื่องพิมพ์ Bluetooth สำเร็จ`,
                  )
                }}
                className="flex-1 rounded-xl bg-sky-600 px-4 py-2.5 text-xs font-bold text-white hover:bg-sky-700"
              >
                ส่งคำสั่งพิมพ์ Bluetooth ทันที
              </button>
              <button
                type="button"
                onClick={() => window.print()}
                className="rounded-xl border border-slate-200 px-3.5 py-2.5 text-xs font-semibold text-slate-700 hover:bg-slate-50"
              >
                Web Print
              </button>
            </div>
          </div>
        </div>
      )}
    </>
  )
}

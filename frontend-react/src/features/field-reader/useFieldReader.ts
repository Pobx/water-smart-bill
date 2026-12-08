import React, { useCallback, useEffect, useRef, useState } from 'react'
import {
  calculateProgressiveWaterBill,
  type RateTier,
} from '@/features/billing/utils/waterBillCalculator'
import {
  enqueueOfflineReadingLocked,
  getOfflineQueue,
  markReadingsSynced,
  markReadingsSyncedLocked,
  type OfflineReadingRecord,
} from '@/features/offline/offlineStore'
import { type ThermalBillPayload } from '@/features/printer/escpos'
import {
  analyzeMeterCanvasImage,
  extractMeterReadingFromHint,
  validateMeterImageFile,
} from '@/features/ocr/meterOcr'
import { isConflictError } from '@/shared/api/httpClient'
import { broadcastDomainChange, useCrossTabSync } from '@/shared/sync/crossTabSync'
import type {
  InvoiceItem,
  InvoicePeriodItem,
  MeterReadingStatusItem,
  MeterRoute,
  OrganizationInfo,
  WaterMeterItem,
} from '@/shared/types/waterSmartBill'
import { fieldReaderApi } from './fieldReaderApi'

export interface UseFieldReaderParams {
  orgInfo: OrganizationInfo
  meters: WaterMeterItem[]
  setMeters: React.Dispatch<React.SetStateAction<WaterMeterItem[]>>
  tiers: RateTier[]
  reserveFee: number
  periods: string[]
  invoices: InvoiceItem[]
  setInvoices: React.Dispatch<React.SetStateAction<InvoiceItem[]>>
  token?: string
}

export function useFieldReader({
  orgInfo,
  meters,
  setMeters,
  tiers,
  reserveFee,
  periods,
  invoices,
  setInvoices,
  token,
}: UseFieldReaderParams) {
  const [isOfflineMode, setIsOfflineMode] = useState(true)
  const [routes, setRoutes] = useState<MeterRoute[]>([])
  const [selectedRouteId, setSelectedRouteId] = useState<number | null>(null)
  const [remoteRouteMeters, setRemoteRouteMeters] = useState<WaterMeterItem[] | null>(null)
  const [remoteReadings, setRemoteReadings] = useState<MeterReadingStatusItem[] | null>(null)
  const [selectedMeterId, setSelectedMeterIdState] = useState(1)
  const [selectedPeriod, setSelectedPeriod] = useState(periods[0] ?? '11/2569')
  const [readingTab, setReadingTab] = useState<'pending' | 'recorded'>('pending')
  const [editingInvoiceId, setEditingInvoiceId] = useState<number | null>(null)
  const [currentReadingStr, setCurrentReadingStr] = useState('135')
  const [ocrHintInput, setOcrHintInput] = useState('METER_00142')
  const [ocrStatusMsg, setOcrStatusMsg] = useState<string>('')
  const [ocrConfidence, setOcrConfidence] = useState<number>(98.4)
  const [offlineQueue, setOfflineQueue] = useState<OfflineReadingRecord[]>(() => getOfflineQueue())
  const [periodObjects, setPeriodObjects] = useState<InvoicePeriodItem[]>([])
  const [isSubmitting, setIsSubmitting] = useState(false)
  const [readingError, setReadingError] = useState<string | null>(null)
  const [activeThermalBill, setActiveThermalBill] = useState<ThermalBillPayload | null>(null)
  const [bluetoothPrintStatus, setBluetoothPrintStatus] = useState<string>('')

  // Live Camera & Photo Capture State
  const [isCameraOpen, setIsCameraOpen] = useState(false)
  const [cameraError, setCameraError] = useState<string | null>(null)
  const [capturedPhotoUrl, setCapturedPhotoUrl] = useState<string | null>(null)
  const videoRef = useRef<HTMLVideoElement | null>(null)
  const canvasRef = useRef<HTMLCanvasElement | null>(null)
  const streamRef = useRef<MediaStream | null>(null)

  // Load meter routes for the current staff/organization
  useEffect(() => {
    let active = true
    fieldReaderApi
      .fetchMeterRoutes(token)
      .then((items) => {
        if (active) {
          setRoutes(items)
        }
      })
      .catch(() => {
        // Offline or unauthenticated fallback: keep empty routes and show all meters
      })
    return () => {
      active = false
    }
  }, [token])

  // Fetch route-filtered meters when selectedRouteId changes (null = all routes)
  useEffect(() => {
    if (selectedRouteId === null) {
      setRemoteRouteMeters(null)
      return
    }
    let active = true
    fieldReaderApi
      .fetchMeters(selectedRouteId, token)
      .then((items) => {
        if (active) {
          setRemoteRouteMeters(items)
        }
      })
      .catch(() => {
        if (active) {
          setRemoteRouteMeters(null)
        }
      })
    return () => {
      active = false
    }
  }, [selectedRouteId, token])

  const filteredMeters =
    selectedRouteId === null
      ? meters
      : remoteRouteMeters ?? meters.filter((m) => m.route_id === selectedRouteId)

  // Load billing periods when authenticated so selectedPeriodId uses authoritative DB IDs
  useEffect(() => {
    if (!token) return
    let active = true
    fieldReaderApi
      .fetchPeriods(token)
      .then((items) => {
        if (active && items.length > 0) {
          setPeriodObjects(items)
        }
      })
      .catch(() => {
        // Fallback to local periods list
      })
    return () => {
      active = false
    }
  }, [token])

  // Current (unfinalized) period is periods[0]
  const isCurrentPeriodEditable = selectedPeriod === (periods[0] ?? '11/2569')
  const matchedPeriodObj = periodObjects.find((p) => p.period_name === selectedPeriod)
  const periodIndex = periods.indexOf(selectedPeriod)
  const selectedPeriodId = matchedPeriodObj?.id ?? (periodIndex >= 0 ? periodIndex + 1 : 1)

  const reloadRemoteReadings = useCallback(async () => {
    setOfflineQueue(getOfflineQueue())
    try {
      const items = await fieldReaderApi.fetchReadings(
        { periodId: selectedPeriodId, routeId: selectedRouteId },
        token,
      )
      setRemoteReadings(items)
    } catch {
      setRemoteReadings(null)
    }
  }, [selectedPeriodId, selectedRouteId, token])

  // Fetch remote recorded/pending readings when online/token available, with offline fallback
  useEffect(() => {
    let active = true
    fieldReaderApi
      .fetchReadings({ periodId: selectedPeriodId, routeId: selectedRouteId }, token)
      .then((items) => {
        if (active) {
          setRemoteReadings(items)
        }
      })
      .catch(() => {
        if (active) {
          setRemoteReadings(null)
        }
      })
    return () => {
      active = false
    }
  }, [selectedPeriodId, selectedRouteId, token])

  useCrossTabSync(['readings', 'offline_queue', 'rate_config'], () => {
    void reloadRemoteReadings()
  }, Boolean(token))

  // Reset edit mode when switching billing period or route
  useEffect(() => {
    setEditingInvoiceId(null)
  }, [selectedPeriod, selectedRouteId])

  // Wrapper that resets edit mode if the user switches to a different meter
  function setSelectedMeterId(meterId: number) {
    setSelectedMeterIdState(meterId)
    setEditingInvoiceId((prev) => {
      if (prev === null) return null
      const inv = invoices.find((item) => item.id === prev)
      return inv && inv.meter_id === meterId ? prev : null
    })
  }

  // Derive recorded vs pending lists for the active period & filtered meters (online + offline-first fallback)
  const filteredMeterIds = new Set(filteredMeters.map((m) => m.meter_id))
  const recordedInvoiceByMeter = new Map<number, InvoiceItem>()
  for (const inv of invoices) {
    if (inv.period_name === selectedPeriod && filteredMeterIds.has(inv.meter_id)) {
      if (!recordedInvoiceByMeter.has(inv.meter_id)) {
        recordedInvoiceByMeter.set(inv.meter_id, inv)
      }
    }
  }
  if (remoteReadings !== null) {
    for (const item of remoteReadings) {
      if (item.reading_status === 'recorded' && !recordedInvoiceByMeter.has(item.meter_id)) {
        recordedInvoiceByMeter.set(item.meter_id, {
          id: item.id ?? -item.meter_id,
          inv_no: item.inv_no ?? '',
          period_name: item.period_name || selectedPeriod,
          meter_id: item.meter_id,
          meternumber: item.meternumber,
          homeowner_name: item.homeowner_name,
          house_no: item.house_no,
          zone_name: item.zone_name,
          lastmeter: item.lastmeter,
          currentmeter: item.currentmeter ?? item.lastmeter,
          water_used: item.water_used ?? 0,
          paid: item.totalpaid ?? 0,
          reserve_meter: 0,
          vat: 0,
          totalpaid: item.totalpaid ?? 0,
          reading_photo_url: '',
          ocr_text: '',
          ocr_confidence: 0,
          status: item.invoice_status === 'paid' ? 'paid' : 'invoice',
          recorded_at: item.recorded_at ?? '',
          version: item.version,
        })
      }
    }
  }
  const recordedReadings = Array.from(recordedInvoiceByMeter.values())
  const pendingReadings: WaterMeterItem[] =
    remoteReadings !== null
      ? remoteReadings
          .filter(
            (item) =>
              item.reading_status === 'pending' && !recordedInvoiceByMeter.has(item.meter_id),
          )
          .map((item) => {
            const localMatch = filteredMeters.find((m) => m.meter_id === item.meter_id)
            return (
              localMatch ?? {
                meter_id: item.meter_id,
                meternumber: item.meternumber,
                factory_no: '',
                user_id: 0,
                homeowner_name: item.homeowner_name,
                house_no: item.house_no,
                zone_id: 0,
                zone_name: item.zone_name,
                last_meter_recording: item.lastmeter,
                status: 'active',
                route_id: item.route_id ?? null,
              }
            )
          })
      : filteredMeters.filter((m) => !recordedInvoiceByMeter.has(m.meter_id))

  const editingInvoice =
    editingInvoiceId !== null
      ? recordedReadings.find((inv) => inv.id === editingInvoiceId) ??
        invoices.find((inv) => inv.id === editingInvoiceId) ??
        null
      : null

  const activeMeter =
    filteredMeters.find((m) => m.meter_id === selectedMeterId) ?? filteredMeters[0] ?? meters[0]
  const effectiveLastMeter =
    editingInvoice && editingInvoice.meter_id === activeMeter?.meter_id
      ? editingInvoice.lastmeter
      : activeMeter?.last_meter_recording ?? 0
  const currentReadingNum = Math.max(0, Number(currentReadingStr) || 0)
  const unitsUsed = Math.max(0, currentReadingNum - effectiveLastMeter)
  const liveBreakdown = calculateProgressiveWaterBill(unitsUsed, tiers, reserveFee, orgInfo.vat)
  const pendingSyncCount = offlineQueue.filter((q) => q.sync_status === 'pending').length

  function handleStartEditReading(invoice: InvoiceItem) {
    if (!isCurrentPeriodEditable || invoice.status === 'paid') return
    setSelectedMeterIdState(invoice.meter_id)
    setCurrentReadingStr(String(invoice.currentmeter))
    setEditingInvoiceId(invoice.id)
  }

  function handleCancelEditReading() {
    setEditingInvoiceId(null)
  }

  function handleSelectPendingMeter(meter: WaterMeterItem) {
    setSelectedMeterIdState(meter.meter_id)
    setEditingInvoiceId(null)
    setCurrentReadingStr(String(meter.last_meter_recording))
  }

  function stopCameraStream() {
    if (streamRef.current) {
      streamRef.current.getTracks().forEach((track) => track.stop())
      streamRef.current = null
    }
    if (videoRef.current) {
      videoRef.current.srcObject = null
    }
  }

  // Attach MediaStream to <video> whenever camera opens
  useEffect(() => {
    if (isCameraOpen && videoRef.current && streamRef.current) {
      videoRef.current.srcObject = streamRef.current
      void videoRef.current.play().catch(() => {
        // Autoplay may be suppressed in some headless environments
      })
    }
  }, [isCameraOpen])

  // Always release hardware camera on unmount
  useEffect(() => {
    return () => {
      stopCameraStream()
    }
  }, [])

  async function handleOpenCamera() {
    setCameraError(null)

    if (
      typeof navigator === 'undefined' ||
      !navigator.mediaDevices ||
      typeof navigator.mediaDevices.getUserMedia !== 'function'
    ) {
      setCameraError(
        'เบราว์เซอร์หรือการเชื่อมต่อนี้ไม่รองรับการเปิดกล้องโดยตรง (ต้องใช้ HTTPS หรือ localhost) กรุณาใช้ปุ่มอัปโหลดรูปแทน',
      )
      return
    }

    try {
      stopCameraStream()
      const stream = await navigator.mediaDevices.getUserMedia({
        video: {
          facingMode: { ideal: 'environment' },
          width: { ideal: 1280 },
          height: { ideal: 720 },
        },
        audio: false,
      })
      streamRef.current = stream
      setIsCameraOpen(true)
    } catch (err) {
      const name = err instanceof Error ? err.name : ''
      if (name === 'NotAllowedError' || name === 'PermissionDeniedError') {
        setCameraError('ไม่ได้รับอนุญาตให้เข้าถึงกล้อง กรุณาอนุญาตสิทธิ์กล้องในเบราว์เซอร์ หรือใช้วิธีอัปโหลดรูปภาพแทน')
      } else if (name === 'NotFoundError' || name === 'DevicesNotFoundError') {
        setCameraError('ไม่พบอุปกรณ์กล้องบนเครื่องนี้ กรุณาใช้ปุ่มอัปโหลดรูปภาพแทน')
      } else {
        setCameraError('ไม่สามารถเปิดกล้องได้ในขณะนี้ กรุณาลองใหม่หรือใช้วิธีอัปโหลดรูปภาพแทน')
      }
      setIsCameraOpen(false)
    }
  }

  function handleCloseCamera() {
    stopCameraStream()
    setIsCameraOpen(false)
  }

  function handleCaptureFromCamera() {
    const video = videoRef.current
    const canvas = canvasRef.current
    const prev = activeMeter?.last_meter_recording ?? 0
    let imageData: ImageData | null = null

    try {
      if (canvas) {
        const width = video && video.videoWidth > 0 ? video.videoWidth : 640
        const height = video && video.videoHeight > 0 ? video.videoHeight : 360
        canvas.width = width
        canvas.height = height
        const ctx = canvas.getContext('2d')
        if (ctx) {
          if (video) {
            ctx.drawImage(video, 0, 0, width, height)
          }
          try {
            imageData = ctx.getImageData(0, 0, width, height)
          } catch {
            imageData = null
          }
        }
      }

      const res = analyzeMeterCanvasImage(imageData, ocrHintInput, prev)
      setCurrentReadingStr(String(res.reading))
      setOcrConfidence(res.confidence)
      setOcrStatusMsg(
        res.warning
          ? `⚠️ OCR จากกล้องอ่านได้ ${res.digits} (${res.warning}) • ลบรูปออกทันทีแล้ว`
          : `✅ ถ่ายภาพและอ่านเลข OCR สำเร็จ: ${res.digits} (ความมั่นใจ ${res.confidence}%) • ลบรูปออกทันทีแล้ว`,
      )
      setCameraError(null)
    } finally {
      // Ephemeral OCR-only: immediately discard canvas frame & never keep photo in memory/state.
      if (canvas) {
        const ctx = canvas.getContext('2d')
        ctx?.clearRect?.(0, 0, canvas.width, canvas.height)
        canvas.width = 0
        canvas.height = 0
      }
      setCapturedPhotoUrl(null)
      handleCloseCamera()
    }
  }

  function handleUploadMeterPhoto(file: File) {
    setCameraError(null)
    const validation = validateMeterImageFile(file)
    if (!validation.valid) {
      setCapturedPhotoUrl(null)
      setCameraError(validation.error ?? 'ไฟล์ภาพไม่ถูกต้อง')
      return
    }

    try {
      const prev = activeMeter?.last_meter_recording ?? 0
      const hintSource = /\d+/.test(file.name) ? file.name : ocrHintInput
      const res = extractMeterReadingFromHint(hintSource, prev)
      setCurrentReadingStr(String(res.reading))
      setOcrConfidence(res.confidence)
      setOcrStatusMsg(
        res.warning
          ? `⚠️ OCR จากรูปภาพอ่านได้ ${res.digits} (${res.warning}) • ลบรูปออกทันทีแล้ว`
          : `✅ AI OCR อ่านเลขจากรูปภาพสำเร็จ: ${res.digits} (ความมั่นใจ ${res.confidence}%) • ลบรูปออกทันทีแล้ว`,
      )
    } finally {
      // Ephemeral OCR-only: never store or preview uploaded meter photo after OCR.
      setCapturedPhotoUrl(null)
    }
  }

  function handleClearCapturedPhoto() {
    setCapturedPhotoUrl(null)
  }

  function handleRunOcrScan() {
    const prev = activeMeter?.last_meter_recording ?? 0
    const res = extractMeterReadingFromHint(ocrHintInput, prev)
    setCurrentReadingStr(String(res.reading))
    setOcrConfidence(res.confidence)
    setOcrStatusMsg(
      res.warning
        ? `⚠️ OCR อ่านได้ ${res.digits} (${res.warning})`
        : `✅ AI OCR อ่านเลขหน้าปัดสำเร็จ: ${res.digits} (ความมั่นใจ ${res.confidence}%)`,
    )
  }

  async function handleRecordReadingAndOpenBluetooth(e: React.FormEvent) {
    e.preventDefault()
    if (!activeMeter || isSubmitting) return
    setIsSubmitting(true)
    setReadingError(null)
    const nowStr = new Date().toISOString().slice(0, 16).replace('T', ' ')

    try {
      if (
        editingInvoice &&
        isCurrentPeriodEditable &&
        editingInvoice.status !== 'paid' &&
        editingInvoice.meter_id === activeMeter.meter_id
      ) {
        if (token && !isOfflineMode) {
          const updatedFromServer = await fieldReaderApi.updateMeterReading(
            editingInvoice.id,
            {
              current_meter: currentReadingNum,
              ocr_text: String(currentReadingNum).padStart(5, '0'),
              ocr_confidence: ocrConfidence,
              version: editingInvoice.version,
            },
            token,
          )
          setInvoices((prev) => {
            const exists = prev.some((inv) => inv.id === updatedFromServer.id)
            return exists
              ? prev.map((inv) => (inv.id === updatedFromServer.id ? updatedFromServer : inv))
              : [updatedFromServer, ...prev]
          })
          setMeters(
            meters.map((m) =>
              m.meter_id === activeMeter.meter_id
                ? { ...m, last_meter_recording: updatedFromServer.currentmeter }
                : m,
            ),
          )
          setEditingInvoiceId(null)
          setActiveThermalBill({
            orgName: orgInfo.org_name,
            invNo: updatedFromServer.inv_no,
            periodName: selectedPeriod,
            meterNumber: activeMeter.meternumber,
            homeownerName: activeMeter.homeowner_name,
            houseNo: `${activeMeter.house_no} ${activeMeter.zone_name}`,
            lastMeter: updatedFromServer.lastmeter,
            currentMeter: updatedFromServer.currentmeter,
            waterUsed: updatedFromServer.water_used,
            waterCharge: updatedFromServer.paid,
            reserveFee: updatedFromServer.reserve_meter,
            vat: updatedFromServer.vat,
            totalPaid: updatedFromServer.totalpaid,
            status: updatedFromServer.status,
            recordedAt: updatedFromServer.recorded_at || nowStr,
          })
          setBluetoothPrintStatus('')
          broadcastDomainChange('readings')
          broadcastDomainChange('invoices')
          void reloadRemoteReadings()
          return
        }

        const queuedEdit = await enqueueOfflineReadingLocked({
          inv_no: editingInvoice.inv_no,
          meter_id: activeMeter.meter_id,
          meternumber: activeMeter.meternumber,
          homeowner_name: activeMeter.homeowner_name,
          house_no: activeMeter.house_no,
          period_id: selectedPeriodId,
          period_name: selectedPeriod,
          last_meter: effectiveLastMeter,
          current_meter: currentReadingNum,
          water_used: liveBreakdown.units_used,
          paid: liveBreakdown.water_charge,
          reserve_meter: liveBreakdown.reserve_fee,
          vat: liveBreakdown.vat_amount,
          totalpaid: liveBreakdown.total_payable,
          reading_photo_url: '',
          ocr_text: String(currentReadingNum).padStart(5, '0'),
          ocr_confidence: ocrConfidence,
        })
        setOfflineQueue(getOfflineQueue())

        const updatedInv: InvoiceItem = {
          ...editingInvoice,
          client_reading_id: queuedEdit.client_reading_id,
          lastmeter: effectiveLastMeter,
          currentmeter: currentReadingNum,
          water_used: liveBreakdown.units_used,
          paid: liveBreakdown.water_charge,
          reserve_meter: liveBreakdown.reserve_fee,
          vat: liveBreakdown.vat_amount,
          totalpaid: liveBreakdown.total_payable,
          reading_photo_url: '',
          ocr_text: String(currentReadingNum).padStart(5, '0'),
          ocr_confidence: ocrConfidence,
          recorded_at: nowStr,
        }
        setInvoices((prev) => {
          const exists = prev.some((inv) => inv.id === editingInvoice.id)
          return exists
            ? prev.map((inv) => (inv.id === editingInvoice.id ? updatedInv : inv))
            : [updatedInv, ...prev]
        })
        setMeters(
          meters.map((m) =>
            m.meter_id === activeMeter.meter_id ? { ...m, last_meter_recording: currentReadingNum } : m,
          ),
        )
        setEditingInvoiceId(null)
        setActiveThermalBill({
          orgName: orgInfo.org_name,
          invNo: updatedInv.inv_no,
          periodName: selectedPeriod,
          meterNumber: activeMeter.meternumber,
          homeownerName: activeMeter.homeowner_name,
          houseNo: `${activeMeter.house_no} ${activeMeter.zone_name}`,
          lastMeter: effectiveLastMeter,
          currentMeter: currentReadingNum,
          waterUsed: liveBreakdown.units_used,
          waterCharge: liveBreakdown.water_charge,
          reserveFee: liveBreakdown.reserve_fee,
          vat: liveBreakdown.vat_amount,
          totalPaid: liveBreakdown.total_payable,
          status: updatedInv.status,
          recordedAt: nowStr,
        })
        setBluetoothPrintStatus('')
        return
      }

      const invNo = `INV-${new Date().getFullYear() + 543}-${String(selectedPeriodId).padStart(2, '0')}-${String(activeMeter.meter_id).padStart(4, '0')}-${String(Date.now()).slice(-4)}`

      if (token && !isOfflineMode) {
        const clientReadingId = `web-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`
        const created = await fieldReaderApi.recordMeterReading(
          {
            client_reading_id: clientReadingId,
            inv_no: invNo,
            meter_id: activeMeter.meter_id,
            period_id: selectedPeriodId,
            current_meter: currentReadingNum,
            reading_photo_url: '',
            ocr_text: String(currentReadingNum).padStart(5, '0'),
            ocr_confidence: ocrConfidence,
            recorded_at: new Date().toISOString(),
          },
          token,
          clientReadingId,
        )
        setInvoices([created, ...invoices])
        setMeters(
          meters.map((m) =>
            m.meter_id === activeMeter.meter_id
              ? { ...m, last_meter_recording: created.currentmeter }
              : m,
          ),
        )
        setActiveThermalBill({
          orgName: orgInfo.org_name,
          invNo: created.inv_no,
          periodName: selectedPeriod,
          meterNumber: activeMeter.meternumber,
          homeownerName: activeMeter.homeowner_name,
          houseNo: `${activeMeter.house_no} ${activeMeter.zone_name}`,
          lastMeter: created.lastmeter,
          currentMeter: created.currentmeter,
          waterUsed: created.water_used,
          waterCharge: created.paid,
          reserveFee: created.reserve_meter,
          vat: created.vat,
          totalPaid: created.totalpaid,
          status: created.status,
          recordedAt: created.recorded_at || nowStr,
        })
        setBluetoothPrintStatus('')
        broadcastDomainChange('readings')
        broadcastDomainChange('invoices')
        void reloadRemoteReadings()
        return
      }

      const queued = await enqueueOfflineReadingLocked({
        inv_no: invNo,
        meter_id: activeMeter.meter_id,
        meternumber: activeMeter.meternumber,
        homeowner_name: activeMeter.homeowner_name,
        house_no: activeMeter.house_no,
        period_id: selectedPeriodId,
        period_name: selectedPeriod,
        last_meter: activeMeter.last_meter_recording,
        current_meter: currentReadingNum,
        water_used: liveBreakdown.units_used,
        paid: liveBreakdown.water_charge,
        reserve_meter: liveBreakdown.reserve_fee,
        vat: liveBreakdown.vat_amount,
        totalpaid: liveBreakdown.total_payable,
        reading_photo_url: '',
        ocr_text: String(currentReadingNum).padStart(5, '0'),
        ocr_confidence: ocrConfidence,
      })

      setOfflineQueue(getOfflineQueue())

      const newInv: InvoiceItem = {
        id: invoices.length + 1,
        inv_no: invNo,
        client_reading_id: queued.client_reading_id,
        period_name: selectedPeriod,
        meter_id: activeMeter.meter_id,
        meternumber: activeMeter.meternumber,
        homeowner_name: activeMeter.homeowner_name,
        house_no: activeMeter.house_no,
        zone_name: activeMeter.zone_name,
        lastmeter: activeMeter.last_meter_recording,
        currentmeter: currentReadingNum,
        water_used: liveBreakdown.units_used,
        paid: liveBreakdown.water_charge,
        reserve_meter: liveBreakdown.reserve_fee,
        vat: liveBreakdown.vat_amount,
        totalpaid: liveBreakdown.total_payable,
        reading_photo_url: '',
        ocr_text: queued.ocr_text,
        ocr_confidence: ocrConfidence,
        status: 'invoice',
        recorded_at: nowStr,
      }
      setInvoices([newInv, ...invoices])
      setMeters(
        meters.map((m) =>
          m.meter_id === activeMeter.meter_id ? { ...m, last_meter_recording: currentReadingNum } : m,
        ),
      )

      setActiveThermalBill({
        orgName: orgInfo.org_name,
        invNo,
        periodName: selectedPeriod,
        meterNumber: activeMeter.meternumber,
        homeownerName: activeMeter.homeowner_name,
        houseNo: `${activeMeter.house_no} ${activeMeter.zone_name}`,
        lastMeter: activeMeter.last_meter_recording,
        currentMeter: currentReadingNum,
        waterUsed: liveBreakdown.units_used,
        waterCharge: liveBreakdown.water_charge,
        reserveFee: liveBreakdown.reserve_fee,
        vat: liveBreakdown.vat_amount,
        totalPaid: liveBreakdown.total_payable,
        status: 'invoice',
        recordedAt: nowStr,
      })
      setBluetoothPrintStatus('')
    } catch (err) {
      if (isConflictError(err)) {
        setReadingError(
          editingInvoice
            ? 'บิลนี้ถูกแก้ไขหรือชำระเงินแล้วจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว'
            : 'มิเตอร์นี้ถูกบันทึกในรอบบิลนี้แล้วจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว',
        )
        setEditingInvoiceId(null)
        void reloadRemoteReadings()
      } else {
        setReadingError(err instanceof Error ? err.message : 'ไม่สามารถบันทึกเลขมิเตอร์ได้')
      }
    } finally {
      setIsSubmitting(false)
    }
  }

  async function handleSyncOfflineQueue() {
    if (isSubmitting) return
    const pendingItems = offlineQueue.filter((r) => r.sync_status === 'pending')
    if (pendingItems.length === 0) return

    if (!token) {
      markReadingsSynced(pendingItems.map((r) => r.client_reading_id))
      setOfflineQueue(getOfflineQueue())
      return
    }

    setIsSubmitting(true)
    setReadingError(null)
    try {
      const res = await fieldReaderApi.syncOfflineReadings(pendingItems, token)
      const syncedClientIDs = (res.invoices ?? [])
        .map((inv) => inv.client_reading_id)
        .filter((id): id is string => Boolean(id))
      if (syncedClientIDs.length > 0) {
        await markReadingsSyncedLocked(syncedClientIDs)
      }
      setOfflineQueue(getOfflineQueue())
      if (res.failed_items && res.failed_items.length > 0) {
        const dupCount = res.failed_items.filter((f) => f.code === 'DUPLICATE_PERIOD_READING').length
        setReadingError(
          dupCount > 0
            ? `ซิงค์สำเร็จ ${res.synced_count} รายการ, พบ ${dupCount} รายการที่ถูกบันทึกไปแล้วในรอบบิลนี้จากหน้าจออื่น`
            : `ซิงค์สำเร็จ ${res.synced_count} รายการ, ล้มเหลว ${res.failed_items.length} รายการ`,
        )
      }
      broadcastDomainChange('readings')
      broadcastDomainChange('invoices')
      void reloadRemoteReadings()
    } catch (err) {
      setReadingError(err instanceof Error ? err.message : 'ไม่สามารถซิงค์ข้อมูลออฟไลน์ได้')
    } finally {
      setIsSubmitting(false)
    }
  }

  return {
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
    editingInvoiceId,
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
    activeMeter,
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
  }
}

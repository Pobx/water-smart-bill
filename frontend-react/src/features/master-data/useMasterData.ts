import React, { useCallback, useEffect, useState } from 'react'
import { isConflictError } from '@/shared/api/httpClient'
import { broadcastDomainChange, useCrossTabSync } from '@/shared/sync/crossTabSync'
import {
  makeDefaultAvatarDataUri,
  type Homeowner,
  type OrganizationInfo,
  type VillageZone,
} from '@/shared/types/waterSmartBill'
import { masterDataApi } from './masterDataApi'

export function useMasterData(token?: string) {
  const [orgInfo, setOrgInfo] = useState<OrganizationInfo>({
    org_code: 'HSG1',
    org_name: 'องค์การบริหารส่วนตำบลห้องแซง',
    tambon_name: 'ห้องแซง',
    district_name: 'เลิงนกทา',
    province_name: 'ยโสธร',
    zipcode: '35120',
    phone: '045-777-111',
    dept_name: 'กองการประปา อบต.ห้องแซง',
    vat: 7,
  })
  const [isSavingOrg, setIsSavingOrg] = useState(false)
  const [masterError, setMasterError] = useState<string | null>(null)
  const [masterSuccess, setMasterSuccess] = useState<string | null>(null)

  const loadOrganization = useCallback(async () => {
    if (!token) return
    try {
      const remote = await masterDataApi.getOrganization(token)
      if (!remote) return
      setOrgInfo((prev) => ({
        ...prev,
        org_code: remote.org_code || prev.org_code,
        org_name: remote.org_name || prev.org_name,
        tambon_name: remote.tambon_name || prev.tambon_name,
        district_name: remote.district_name || prev.district_name,
        province_name: remote.province_name || prev.province_name,
        zipcode: remote.org_zipcode || prev.zipcode,
        phone: remote.org_phone || prev.phone,
        dept_name: remote.org_dept_name || prev.dept_name,
        org_logo_img: remote.org_logo_img ?? prev.org_logo_img,
        vat: typeof remote.vat === 'number' ? remote.vat : prev.vat,
        qr_payment_mode: remote.qr_payment_mode ?? prev.qr_payment_mode,
        qr_biller_id: remote.qr_biller_id ?? prev.qr_biller_id,
        qr_promptpay_id: remote.qr_promptpay_id ?? prev.qr_promptpay_id,
        qr_merchant_name: remote.qr_merchant_name ?? prev.qr_merchant_name,
        payment_due_days: remote.payment_due_days ?? prev.payment_due_days,
        version: remote.version ?? prev.version,
      }))
    } catch {
      // Keep local defaults when offline or in unit tests
    }
  }, [token])

  useEffect(() => {
    void loadOrganization()
  }, [loadOrganization])

  useCrossTabSync(['master_data', 'rate_config'], () => {
    void loadOrganization()
  }, Boolean(token))

  async function handleSaveOrganization() {
    if (isSavingOrg) return
    setIsSavingOrg(true)
    setMasterError(null)
    setMasterSuccess(null)
    try {
      if (token) {
        const updated = await masterDataApi.upsertOrganization(
          {
            org_code: orgInfo.org_code,
            org_name: orgInfo.org_name,
            org_zipcode: orgInfo.zipcode,
            org_phone: orgInfo.phone,
            org_dept_name: orgInfo.dept_name,
            org_logo_img: orgInfo.org_logo_img,
            vat: orgInfo.vat,
            qr_payment_mode: orgInfo.qr_payment_mode,
            qr_biller_id: orgInfo.qr_biller_id,
            qr_promptpay_id: orgInfo.qr_promptpay_id,
            qr_merchant_name: orgInfo.qr_merchant_name,
            payment_due_days: orgInfo.payment_due_days,
            version: orgInfo.version,
          },
          token,
        )
        setOrgInfo((prev) => ({
          ...prev,
          org_name: updated.org_name || prev.org_name,
          version: updated.version ?? prev.version,
        }))
        broadcastDomainChange('master_data')
      }
      setMasterSuccess('บันทึกข้อมูล อบต. สำเร็จ')
    } catch (err) {
      if (isConflictError(err)) {
        setMasterError('ข้อมูล อบต. ถูกแก้ไขโดยหน้าจออื่น ระบบได้โหลดข้อมูลล่าสุดแล้ว')
        await loadOrganization()
      } else {
        setMasterError(err instanceof Error ? err.message : 'ไม่สามารถบันทึกข้อมูล อบต. ได้')
      }
    } finally {
      setIsSavingOrg(false)
    }
  }

  const [zones, setZones] = useState<VillageZone[]>([
    { id: 1, moo_no: 1, zone_name: 'หมู่ที่ 1 บ้านห้องแซงเหนือ', tambon_name: 'ห้องแซง', subzone_name: 'สายจดที่ 1 (คุ้มวัดเหนือ)' },
    { id: 2, moo_no: 2, zone_name: 'หมู่ที่ 2 บ้านห้องแซงใต้', tambon_name: 'ห้องแซง', subzone_name: 'สายจดที่ 2 (คุ้มตลาดใต้)' },
  ])
  const [newZoneMoo, setNewZoneMoo] = useState('3')
  const [newZoneName, setNewZoneName] = useState('')
  const [newSubzoneName, setNewSubzoneName] = useState('')

  const [homeowners, setHomeowners] = useState<Homeowner[]>([
    {
      id: 1,
      prefix: 'นาย',
      firstname: 'สมหมาย',
      lastname: 'ใจดี',
      house_no: '101/1',
      zone_id: 1,
      zone_name: 'หมู่ที่ 1 บ้านห้องแซงเหนือ',
      tambon_name: 'ห้องแซง',
      phone: '081-234-5678',
      line_user_id: 'U1001_SOMMAI',
      image: '',
      avatar_url: makeDefaultAvatarDataUri('สมหมาย ใจดี'),
    },
    {
      id: 2,
      prefix: 'นาง',
      firstname: 'มาลี',
      lastname: 'ศรีสุข',
      house_no: '205/4',
      zone_id: 2,
      zone_name: 'หมู่ที่ 2 บ้านห้องแซงใต้',
      tambon_name: 'ห้องแซง',
      phone: '089-876-5432',
      line_user_id: 'U1002_MALEE',
      image: '',
      avatar_url: makeDefaultAvatarDataUri('มาลี ศรีสุข'),
    },
  ])

  const [prefix, setPrefix] = useState('นาย')
  const [firstName, setFirstName] = useState('')
  const [lastName, setLastName] = useState('')
  const [houseNo, setHouseNo] = useState('')
  const [selectedZoneId, setSelectedZoneId] = useState(1)
  const [phone, setPhone] = useState('')
  const [uploadedAvatarDataUrl, setUploadedAvatarDataUrl] = useState('')

  function handleAddVillage(e: React.FormEvent) {
    e.preventDefault()
    if (!newZoneName.trim()) return
    const nextId = zones.length + 1
    setZones([
      ...zones,
      {
        id: nextId,
        moo_no: Number(newZoneMoo) || nextId,
        zone_name: newZoneName.trim(),
        tambon_name: orgInfo.tambon_name,
        subzone_name: newSubzoneName.trim() || `สายจดที่ ${nextId}`,
      },
    ])
    setNewZoneName('')
    setNewSubzoneName('')
  }

  function handleAddHomeowner(e: React.FormEvent) {
    e.preventDefault()
    if (!firstName.trim() || !houseNo.trim()) return
    const zone = zones.find((z) => z.id === selectedZoneId) ?? zones[0]
    const nextId = homeowners.length + 1
    const fallbackAvatar = uploadedAvatarDataUrl.trim()
      ? uploadedAvatarDataUrl.trim()
      : makeDefaultAvatarDataUri(`${firstName} ${lastName}`)
    const newOwner: Homeowner = {
      id: nextId,
      prefix,
      firstname: firstName.trim(),
      lastname: lastName.trim(),
      house_no: houseNo.trim(),
      zone_id: zone.id,
      zone_name: zone.zone_name,
      tambon_name: orgInfo.tambon_name,
      phone: phone.trim() || '080-000-0000',
      line_user_id: `U_AUTO_${nextId}`,
      image: uploadedAvatarDataUrl.trim(),
      avatar_url: fallbackAvatar,
    }
    setHomeowners([...homeowners, newOwner])
    setFirstName('')
    setLastName('')
    setHouseNo('')
    setPhone('')
    setUploadedAvatarDataUrl('')
  }

  return {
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
    uploadedAvatarDataUrl,
    setUploadedAvatarDataUrl,
    handleAddVillage,
    handleAddHomeowner,
  }
}

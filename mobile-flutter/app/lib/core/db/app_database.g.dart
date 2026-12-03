// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $OrgProfilesTable extends OrgProfiles
    with TableInfo<$OrgProfilesTable, OrgProfile> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OrgProfilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _orgIdMeta = const VerificationMeta('orgId');
  @override
  late final GeneratedColumn<int> orgId = GeneratedColumn<int>(
    'org_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _orgCodeMeta = const VerificationMeta(
    'orgCode',
  );
  @override
  late final GeneratedColumn<String> orgCode = GeneratedColumn<String>(
    'org_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _orgNameMeta = const VerificationMeta(
    'orgName',
  );
  @override
  late final GeneratedColumn<String> orgName = GeneratedColumn<String>(
    'org_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _addressMeta = const VerificationMeta(
    'address',
  );
  @override
  late final GeneratedColumn<String> address = GeneratedColumn<String>(
    'address',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _phoneMeta = const VerificationMeta('phone');
  @override
  late final GeneratedColumn<String> phone = GeneratedColumn<String>(
    'phone',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _vatPercentMeta = const VerificationMeta(
    'vatPercent',
  );
  @override
  late final GeneratedColumn<double> vatPercent = GeneratedColumn<double>(
    'vat_percent',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _liffUrlMeta = const VerificationMeta(
    'liffUrl',
  );
  @override
  late final GeneratedColumn<String> liffUrl = GeneratedColumn<String>(
    'liff_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _meterPrefixMeta = const VerificationMeta(
    'meterPrefix',
  );
  @override
  late final GeneratedColumn<String> meterPrefix = GeneratedColumn<String>(
    'meter_prefix',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    orgId,
    orgCode,
    orgName,
    address,
    phone,
    vatPercent,
    liffUrl,
    meterPrefix,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'org_profile';
  @override
  VerificationContext validateIntegrity(
    Insertable<OrgProfile> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('org_id')) {
      context.handle(
        _orgIdMeta,
        orgId.isAcceptableOrUnknown(data['org_id']!, _orgIdMeta),
      );
    }
    if (data.containsKey('org_code')) {
      context.handle(
        _orgCodeMeta,
        orgCode.isAcceptableOrUnknown(data['org_code']!, _orgCodeMeta),
      );
    }
    if (data.containsKey('org_name')) {
      context.handle(
        _orgNameMeta,
        orgName.isAcceptableOrUnknown(data['org_name']!, _orgNameMeta),
      );
    } else if (isInserting) {
      context.missing(_orgNameMeta);
    }
    if (data.containsKey('address')) {
      context.handle(
        _addressMeta,
        address.isAcceptableOrUnknown(data['address']!, _addressMeta),
      );
    }
    if (data.containsKey('phone')) {
      context.handle(
        _phoneMeta,
        phone.isAcceptableOrUnknown(data['phone']!, _phoneMeta),
      );
    }
    if (data.containsKey('vat_percent')) {
      context.handle(
        _vatPercentMeta,
        vatPercent.isAcceptableOrUnknown(data['vat_percent']!, _vatPercentMeta),
      );
    }
    if (data.containsKey('liff_url')) {
      context.handle(
        _liffUrlMeta,
        liffUrl.isAcceptableOrUnknown(data['liff_url']!, _liffUrlMeta),
      );
    }
    if (data.containsKey('meter_prefix')) {
      context.handle(
        _meterPrefixMeta,
        meterPrefix.isAcceptableOrUnknown(
          data['meter_prefix']!,
          _meterPrefixMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {orgId};
  @override
  OrgProfile map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OrgProfile(
      orgId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}org_id'],
      )!,
      orgCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}org_code'],
      )!,
      orgName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}org_name'],
      )!,
      address: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}address'],
      )!,
      phone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}phone'],
      )!,
      vatPercent: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}vat_percent'],
      )!,
      liffUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}liff_url'],
      )!,
      meterPrefix: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meter_prefix'],
      )!,
    );
  }

  @override
  $OrgProfilesTable createAlias(String alias) {
    return $OrgProfilesTable(attachedDatabase, alias);
  }
}

class OrgProfile extends DataClass implements Insertable<OrgProfile> {
  final int orgId;
  final String orgCode;
  final String orgName;
  final String address;
  final String phone;
  final double vatPercent;
  final String liffUrl;
  final String meterPrefix;
  const OrgProfile({
    required this.orgId,
    required this.orgCode,
    required this.orgName,
    required this.address,
    required this.phone,
    required this.vatPercent,
    required this.liffUrl,
    required this.meterPrefix,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['org_id'] = Variable<int>(orgId);
    map['org_code'] = Variable<String>(orgCode);
    map['org_name'] = Variable<String>(orgName);
    map['address'] = Variable<String>(address);
    map['phone'] = Variable<String>(phone);
    map['vat_percent'] = Variable<double>(vatPercent);
    map['liff_url'] = Variable<String>(liffUrl);
    map['meter_prefix'] = Variable<String>(meterPrefix);
    return map;
  }

  OrgProfilesCompanion toCompanion(bool nullToAbsent) {
    return OrgProfilesCompanion(
      orgId: Value(orgId),
      orgCode: Value(orgCode),
      orgName: Value(orgName),
      address: Value(address),
      phone: Value(phone),
      vatPercent: Value(vatPercent),
      liffUrl: Value(liffUrl),
      meterPrefix: Value(meterPrefix),
    );
  }

  factory OrgProfile.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OrgProfile(
      orgId: serializer.fromJson<int>(json['orgId']),
      orgCode: serializer.fromJson<String>(json['orgCode']),
      orgName: serializer.fromJson<String>(json['orgName']),
      address: serializer.fromJson<String>(json['address']),
      phone: serializer.fromJson<String>(json['phone']),
      vatPercent: serializer.fromJson<double>(json['vatPercent']),
      liffUrl: serializer.fromJson<String>(json['liffUrl']),
      meterPrefix: serializer.fromJson<String>(json['meterPrefix']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'orgId': serializer.toJson<int>(orgId),
      'orgCode': serializer.toJson<String>(orgCode),
      'orgName': serializer.toJson<String>(orgName),
      'address': serializer.toJson<String>(address),
      'phone': serializer.toJson<String>(phone),
      'vatPercent': serializer.toJson<double>(vatPercent),
      'liffUrl': serializer.toJson<String>(liffUrl),
      'meterPrefix': serializer.toJson<String>(meterPrefix),
    };
  }

  OrgProfile copyWith({
    int? orgId,
    String? orgCode,
    String? orgName,
    String? address,
    String? phone,
    double? vatPercent,
    String? liffUrl,
    String? meterPrefix,
  }) => OrgProfile(
    orgId: orgId ?? this.orgId,
    orgCode: orgCode ?? this.orgCode,
    orgName: orgName ?? this.orgName,
    address: address ?? this.address,
    phone: phone ?? this.phone,
    vatPercent: vatPercent ?? this.vatPercent,
    liffUrl: liffUrl ?? this.liffUrl,
    meterPrefix: meterPrefix ?? this.meterPrefix,
  );
  OrgProfile copyWithCompanion(OrgProfilesCompanion data) {
    return OrgProfile(
      orgId: data.orgId.present ? data.orgId.value : this.orgId,
      orgCode: data.orgCode.present ? data.orgCode.value : this.orgCode,
      orgName: data.orgName.present ? data.orgName.value : this.orgName,
      address: data.address.present ? data.address.value : this.address,
      phone: data.phone.present ? data.phone.value : this.phone,
      vatPercent: data.vatPercent.present
          ? data.vatPercent.value
          : this.vatPercent,
      liffUrl: data.liffUrl.present ? data.liffUrl.value : this.liffUrl,
      meterPrefix: data.meterPrefix.present
          ? data.meterPrefix.value
          : this.meterPrefix,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OrgProfile(')
          ..write('orgId: $orgId, ')
          ..write('orgCode: $orgCode, ')
          ..write('orgName: $orgName, ')
          ..write('address: $address, ')
          ..write('phone: $phone, ')
          ..write('vatPercent: $vatPercent, ')
          ..write('liffUrl: $liffUrl, ')
          ..write('meterPrefix: $meterPrefix')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    orgId,
    orgCode,
    orgName,
    address,
    phone,
    vatPercent,
    liffUrl,
    meterPrefix,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OrgProfile &&
          other.orgId == this.orgId &&
          other.orgCode == this.orgCode &&
          other.orgName == this.orgName &&
          other.address == this.address &&
          other.phone == this.phone &&
          other.vatPercent == this.vatPercent &&
          other.liffUrl == this.liffUrl &&
          other.meterPrefix == this.meterPrefix);
}

class OrgProfilesCompanion extends UpdateCompanion<OrgProfile> {
  final Value<int> orgId;
  final Value<String> orgCode;
  final Value<String> orgName;
  final Value<String> address;
  final Value<String> phone;
  final Value<double> vatPercent;
  final Value<String> liffUrl;
  final Value<String> meterPrefix;
  const OrgProfilesCompanion({
    this.orgId = const Value.absent(),
    this.orgCode = const Value.absent(),
    this.orgName = const Value.absent(),
    this.address = const Value.absent(),
    this.phone = const Value.absent(),
    this.vatPercent = const Value.absent(),
    this.liffUrl = const Value.absent(),
    this.meterPrefix = const Value.absent(),
  });
  OrgProfilesCompanion.insert({
    this.orgId = const Value.absent(),
    this.orgCode = const Value.absent(),
    required String orgName,
    this.address = const Value.absent(),
    this.phone = const Value.absent(),
    this.vatPercent = const Value.absent(),
    this.liffUrl = const Value.absent(),
    this.meterPrefix = const Value.absent(),
  }) : orgName = Value(orgName);
  static Insertable<OrgProfile> custom({
    Expression<int>? orgId,
    Expression<String>? orgCode,
    Expression<String>? orgName,
    Expression<String>? address,
    Expression<String>? phone,
    Expression<double>? vatPercent,
    Expression<String>? liffUrl,
    Expression<String>? meterPrefix,
  }) {
    return RawValuesInsertable({
      if (orgId != null) 'org_id': orgId,
      if (orgCode != null) 'org_code': orgCode,
      if (orgName != null) 'org_name': orgName,
      if (address != null) 'address': address,
      if (phone != null) 'phone': phone,
      if (vatPercent != null) 'vat_percent': vatPercent,
      if (liffUrl != null) 'liff_url': liffUrl,
      if (meterPrefix != null) 'meter_prefix': meterPrefix,
    });
  }

  OrgProfilesCompanion copyWith({
    Value<int>? orgId,
    Value<String>? orgCode,
    Value<String>? orgName,
    Value<String>? address,
    Value<String>? phone,
    Value<double>? vatPercent,
    Value<String>? liffUrl,
    Value<String>? meterPrefix,
  }) {
    return OrgProfilesCompanion(
      orgId: orgId ?? this.orgId,
      orgCode: orgCode ?? this.orgCode,
      orgName: orgName ?? this.orgName,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      vatPercent: vatPercent ?? this.vatPercent,
      liffUrl: liffUrl ?? this.liffUrl,
      meterPrefix: meterPrefix ?? this.meterPrefix,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (orgId.present) {
      map['org_id'] = Variable<int>(orgId.value);
    }
    if (orgCode.present) {
      map['org_code'] = Variable<String>(orgCode.value);
    }
    if (orgName.present) {
      map['org_name'] = Variable<String>(orgName.value);
    }
    if (address.present) {
      map['address'] = Variable<String>(address.value);
    }
    if (phone.present) {
      map['phone'] = Variable<String>(phone.value);
    }
    if (vatPercent.present) {
      map['vat_percent'] = Variable<double>(vatPercent.value);
    }
    if (liffUrl.present) {
      map['liff_url'] = Variable<String>(liffUrl.value);
    }
    if (meterPrefix.present) {
      map['meter_prefix'] = Variable<String>(meterPrefix.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OrgProfilesCompanion(')
          ..write('orgId: $orgId, ')
          ..write('orgCode: $orgCode, ')
          ..write('orgName: $orgName, ')
          ..write('address: $address, ')
          ..write('phone: $phone, ')
          ..write('vatPercent: $vatPercent, ')
          ..write('liffUrl: $liffUrl, ')
          ..write('meterPrefix: $meterPrefix')
          ..write(')'))
        .toString();
  }
}

class $PeriodsTable extends Periods with TableInfo<$PeriodsTable, Period> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PeriodsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _orgIdMeta = const VerificationMeta('orgId');
  @override
  late final GeneratedColumn<int> orgId = GeneratedColumn<int>(
    'org_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _periodNameMeta = const VerificationMeta(
    'periodName',
  );
  @override
  late final GeneratedColumn<String> periodName = GeneratedColumn<String>(
    'period_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startDateMeta = const VerificationMeta(
    'startDate',
  );
  @override
  late final GeneratedColumn<String> startDate = GeneratedColumn<String>(
    'start_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endDateMeta = const VerificationMeta(
    'endDate',
  );
  @override
  late final GeneratedColumn<String> endDate = GeneratedColumn<String>(
    'end_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    orgId,
    periodName,
    startDate,
    endDate,
    status,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'periods';
  @override
  VerificationContext validateIntegrity(
    Insertable<Period> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('org_id')) {
      context.handle(
        _orgIdMeta,
        orgId.isAcceptableOrUnknown(data['org_id']!, _orgIdMeta),
      );
    }
    if (data.containsKey('period_name')) {
      context.handle(
        _periodNameMeta,
        periodName.isAcceptableOrUnknown(data['period_name']!, _periodNameMeta),
      );
    } else if (isInserting) {
      context.missing(_periodNameMeta);
    }
    if (data.containsKey('start_date')) {
      context.handle(
        _startDateMeta,
        startDate.isAcceptableOrUnknown(data['start_date']!, _startDateMeta),
      );
    } else if (isInserting) {
      context.missing(_startDateMeta);
    }
    if (data.containsKey('end_date')) {
      context.handle(
        _endDateMeta,
        endDate.isAcceptableOrUnknown(data['end_date']!, _endDateMeta),
      );
    } else if (isInserting) {
      context.missing(_endDateMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Period map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Period(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      orgId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}org_id'],
      )!,
      periodName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}period_name'],
      )!,
      startDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}start_date'],
      )!,
      endDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}end_date'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
    );
  }

  @override
  $PeriodsTable createAlias(String alias) {
    return $PeriodsTable(attachedDatabase, alias);
  }
}

class Period extends DataClass implements Insertable<Period> {
  final int id;
  final int orgId;
  final String periodName;
  final String startDate;
  final String endDate;
  final String status;
  const Period({
    required this.id,
    required this.orgId,
    required this.periodName,
    required this.startDate,
    required this.endDate,
    required this.status,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['org_id'] = Variable<int>(orgId);
    map['period_name'] = Variable<String>(periodName);
    map['start_date'] = Variable<String>(startDate);
    map['end_date'] = Variable<String>(endDate);
    map['status'] = Variable<String>(status);
    return map;
  }

  PeriodsCompanion toCompanion(bool nullToAbsent) {
    return PeriodsCompanion(
      id: Value(id),
      orgId: Value(orgId),
      periodName: Value(periodName),
      startDate: Value(startDate),
      endDate: Value(endDate),
      status: Value(status),
    );
  }

  factory Period.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Period(
      id: serializer.fromJson<int>(json['id']),
      orgId: serializer.fromJson<int>(json['orgId']),
      periodName: serializer.fromJson<String>(json['periodName']),
      startDate: serializer.fromJson<String>(json['startDate']),
      endDate: serializer.fromJson<String>(json['endDate']),
      status: serializer.fromJson<String>(json['status']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'orgId': serializer.toJson<int>(orgId),
      'periodName': serializer.toJson<String>(periodName),
      'startDate': serializer.toJson<String>(startDate),
      'endDate': serializer.toJson<String>(endDate),
      'status': serializer.toJson<String>(status),
    };
  }

  Period copyWith({
    int? id,
    int? orgId,
    String? periodName,
    String? startDate,
    String? endDate,
    String? status,
  }) => Period(
    id: id ?? this.id,
    orgId: orgId ?? this.orgId,
    periodName: periodName ?? this.periodName,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    status: status ?? this.status,
  );
  Period copyWithCompanion(PeriodsCompanion data) {
    return Period(
      id: data.id.present ? data.id.value : this.id,
      orgId: data.orgId.present ? data.orgId.value : this.orgId,
      periodName: data.periodName.present
          ? data.periodName.value
          : this.periodName,
      startDate: data.startDate.present ? data.startDate.value : this.startDate,
      endDate: data.endDate.present ? data.endDate.value : this.endDate,
      status: data.status.present ? data.status.value : this.status,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Period(')
          ..write('id: $id, ')
          ..write('orgId: $orgId, ')
          ..write('periodName: $periodName, ')
          ..write('startDate: $startDate, ')
          ..write('endDate: $endDate, ')
          ..write('status: $status')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, orgId, periodName, startDate, endDate, status);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Period &&
          other.id == this.id &&
          other.orgId == this.orgId &&
          other.periodName == this.periodName &&
          other.startDate == this.startDate &&
          other.endDate == this.endDate &&
          other.status == this.status);
}

class PeriodsCompanion extends UpdateCompanion<Period> {
  final Value<int> id;
  final Value<int> orgId;
  final Value<String> periodName;
  final Value<String> startDate;
  final Value<String> endDate;
  final Value<String> status;
  const PeriodsCompanion({
    this.id = const Value.absent(),
    this.orgId = const Value.absent(),
    this.periodName = const Value.absent(),
    this.startDate = const Value.absent(),
    this.endDate = const Value.absent(),
    this.status = const Value.absent(),
  });
  PeriodsCompanion.insert({
    this.id = const Value.absent(),
    this.orgId = const Value.absent(),
    required String periodName,
    required String startDate,
    required String endDate,
    required String status,
  }) : periodName = Value(periodName),
       startDate = Value(startDate),
       endDate = Value(endDate),
       status = Value(status);
  static Insertable<Period> custom({
    Expression<int>? id,
    Expression<int>? orgId,
    Expression<String>? periodName,
    Expression<String>? startDate,
    Expression<String>? endDate,
    Expression<String>? status,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (orgId != null) 'org_id': orgId,
      if (periodName != null) 'period_name': periodName,
      if (startDate != null) 'start_date': startDate,
      if (endDate != null) 'end_date': endDate,
      if (status != null) 'status': status,
    });
  }

  PeriodsCompanion copyWith({
    Value<int>? id,
    Value<int>? orgId,
    Value<String>? periodName,
    Value<String>? startDate,
    Value<String>? endDate,
    Value<String>? status,
  }) {
    return PeriodsCompanion(
      id: id ?? this.id,
      orgId: orgId ?? this.orgId,
      periodName: periodName ?? this.periodName,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      status: status ?? this.status,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (orgId.present) {
      map['org_id'] = Variable<int>(orgId.value);
    }
    if (periodName.present) {
      map['period_name'] = Variable<String>(periodName.value);
    }
    if (startDate.present) {
      map['start_date'] = Variable<String>(startDate.value);
    }
    if (endDate.present) {
      map['end_date'] = Variable<String>(endDate.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PeriodsCompanion(')
          ..write('id: $id, ')
          ..write('orgId: $orgId, ')
          ..write('periodName: $periodName, ')
          ..write('startDate: $startDate, ')
          ..write('endDate: $endDate, ')
          ..write('status: $status')
          ..write(')'))
        .toString();
  }
}

class $RateConfigsTable extends RateConfigs
    with TableInfo<$RateConfigsTable, RateConfig> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RateConfigsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _meterTypeIdMeta = const VerificationMeta(
    'meterTypeId',
  );
  @override
  late final GeneratedColumn<int> meterTypeId = GeneratedColumn<int>(
    'meter_type_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _meterTypeNameMeta = const VerificationMeta(
    'meterTypeName',
  );
  @override
  late final GeneratedColumn<String> meterTypeName = GeneratedColumn<String>(
    'meter_type_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _reserveFeeMeta = const VerificationMeta(
    'reserveFee',
  );
  @override
  late final GeneratedColumn<double> reserveFee = GeneratedColumn<double>(
    'reserve_fee',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _vatPercentMeta = const VerificationMeta(
    'vatPercent',
  );
  @override
  late final GeneratedColumn<double> vatPercent = GeneratedColumn<double>(
    'vat_percent',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionHashMeta = const VerificationMeta(
    'versionHash',
  );
  @override
  late final GeneratedColumn<String> versionHash = GeneratedColumn<String>(
    'version_hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    meterTypeId,
    meterTypeName,
    reserveFee,
    vatPercent,
    versionHash,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rate_configs';
  @override
  VerificationContext validateIntegrity(
    Insertable<RateConfig> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('meter_type_id')) {
      context.handle(
        _meterTypeIdMeta,
        meterTypeId.isAcceptableOrUnknown(
          data['meter_type_id']!,
          _meterTypeIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_meterTypeIdMeta);
    }
    if (data.containsKey('meter_type_name')) {
      context.handle(
        _meterTypeNameMeta,
        meterTypeName.isAcceptableOrUnknown(
          data['meter_type_name']!,
          _meterTypeNameMeta,
        ),
      );
    }
    if (data.containsKey('reserve_fee')) {
      context.handle(
        _reserveFeeMeta,
        reserveFee.isAcceptableOrUnknown(data['reserve_fee']!, _reserveFeeMeta),
      );
    } else if (isInserting) {
      context.missing(_reserveFeeMeta);
    }
    if (data.containsKey('vat_percent')) {
      context.handle(
        _vatPercentMeta,
        vatPercent.isAcceptableOrUnknown(data['vat_percent']!, _vatPercentMeta),
      );
    } else if (isInserting) {
      context.missing(_vatPercentMeta);
    }
    if (data.containsKey('version_hash')) {
      context.handle(
        _versionHashMeta,
        versionHash.isAcceptableOrUnknown(
          data['version_hash']!,
          _versionHashMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_versionHashMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RateConfig map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RateConfig(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      meterTypeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}meter_type_id'],
      )!,
      meterTypeName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meter_type_name'],
      )!,
      reserveFee: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}reserve_fee'],
      )!,
      vatPercent: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}vat_percent'],
      )!,
      versionHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}version_hash'],
      )!,
    );
  }

  @override
  $RateConfigsTable createAlias(String alias) {
    return $RateConfigsTable(attachedDatabase, alias);
  }
}

class RateConfig extends DataClass implements Insertable<RateConfig> {
  final int id;
  final int meterTypeId;
  final String meterTypeName;
  final double reserveFee;
  final double vatPercent;
  final String versionHash;
  const RateConfig({
    required this.id,
    required this.meterTypeId,
    required this.meterTypeName,
    required this.reserveFee,
    required this.vatPercent,
    required this.versionHash,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['meter_type_id'] = Variable<int>(meterTypeId);
    map['meter_type_name'] = Variable<String>(meterTypeName);
    map['reserve_fee'] = Variable<double>(reserveFee);
    map['vat_percent'] = Variable<double>(vatPercent);
    map['version_hash'] = Variable<String>(versionHash);
    return map;
  }

  RateConfigsCompanion toCompanion(bool nullToAbsent) {
    return RateConfigsCompanion(
      id: Value(id),
      meterTypeId: Value(meterTypeId),
      meterTypeName: Value(meterTypeName),
      reserveFee: Value(reserveFee),
      vatPercent: Value(vatPercent),
      versionHash: Value(versionHash),
    );
  }

  factory RateConfig.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RateConfig(
      id: serializer.fromJson<int>(json['id']),
      meterTypeId: serializer.fromJson<int>(json['meterTypeId']),
      meterTypeName: serializer.fromJson<String>(json['meterTypeName']),
      reserveFee: serializer.fromJson<double>(json['reserveFee']),
      vatPercent: serializer.fromJson<double>(json['vatPercent']),
      versionHash: serializer.fromJson<String>(json['versionHash']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'meterTypeId': serializer.toJson<int>(meterTypeId),
      'meterTypeName': serializer.toJson<String>(meterTypeName),
      'reserveFee': serializer.toJson<double>(reserveFee),
      'vatPercent': serializer.toJson<double>(vatPercent),
      'versionHash': serializer.toJson<String>(versionHash),
    };
  }

  RateConfig copyWith({
    int? id,
    int? meterTypeId,
    String? meterTypeName,
    double? reserveFee,
    double? vatPercent,
    String? versionHash,
  }) => RateConfig(
    id: id ?? this.id,
    meterTypeId: meterTypeId ?? this.meterTypeId,
    meterTypeName: meterTypeName ?? this.meterTypeName,
    reserveFee: reserveFee ?? this.reserveFee,
    vatPercent: vatPercent ?? this.vatPercent,
    versionHash: versionHash ?? this.versionHash,
  );
  RateConfig copyWithCompanion(RateConfigsCompanion data) {
    return RateConfig(
      id: data.id.present ? data.id.value : this.id,
      meterTypeId: data.meterTypeId.present
          ? data.meterTypeId.value
          : this.meterTypeId,
      meterTypeName: data.meterTypeName.present
          ? data.meterTypeName.value
          : this.meterTypeName,
      reserveFee: data.reserveFee.present
          ? data.reserveFee.value
          : this.reserveFee,
      vatPercent: data.vatPercent.present
          ? data.vatPercent.value
          : this.vatPercent,
      versionHash: data.versionHash.present
          ? data.versionHash.value
          : this.versionHash,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RateConfig(')
          ..write('id: $id, ')
          ..write('meterTypeId: $meterTypeId, ')
          ..write('meterTypeName: $meterTypeName, ')
          ..write('reserveFee: $reserveFee, ')
          ..write('vatPercent: $vatPercent, ')
          ..write('versionHash: $versionHash')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    meterTypeId,
    meterTypeName,
    reserveFee,
    vatPercent,
    versionHash,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RateConfig &&
          other.id == this.id &&
          other.meterTypeId == this.meterTypeId &&
          other.meterTypeName == this.meterTypeName &&
          other.reserveFee == this.reserveFee &&
          other.vatPercent == this.vatPercent &&
          other.versionHash == this.versionHash);
}

class RateConfigsCompanion extends UpdateCompanion<RateConfig> {
  final Value<int> id;
  final Value<int> meterTypeId;
  final Value<String> meterTypeName;
  final Value<double> reserveFee;
  final Value<double> vatPercent;
  final Value<String> versionHash;
  const RateConfigsCompanion({
    this.id = const Value.absent(),
    this.meterTypeId = const Value.absent(),
    this.meterTypeName = const Value.absent(),
    this.reserveFee = const Value.absent(),
    this.vatPercent = const Value.absent(),
    this.versionHash = const Value.absent(),
  });
  RateConfigsCompanion.insert({
    this.id = const Value.absent(),
    required int meterTypeId,
    this.meterTypeName = const Value.absent(),
    required double reserveFee,
    required double vatPercent,
    required String versionHash,
  }) : meterTypeId = Value(meterTypeId),
       reserveFee = Value(reserveFee),
       vatPercent = Value(vatPercent),
       versionHash = Value(versionHash);
  static Insertable<RateConfig> custom({
    Expression<int>? id,
    Expression<int>? meterTypeId,
    Expression<String>? meterTypeName,
    Expression<double>? reserveFee,
    Expression<double>? vatPercent,
    Expression<String>? versionHash,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (meterTypeId != null) 'meter_type_id': meterTypeId,
      if (meterTypeName != null) 'meter_type_name': meterTypeName,
      if (reserveFee != null) 'reserve_fee': reserveFee,
      if (vatPercent != null) 'vat_percent': vatPercent,
      if (versionHash != null) 'version_hash': versionHash,
    });
  }

  RateConfigsCompanion copyWith({
    Value<int>? id,
    Value<int>? meterTypeId,
    Value<String>? meterTypeName,
    Value<double>? reserveFee,
    Value<double>? vatPercent,
    Value<String>? versionHash,
  }) {
    return RateConfigsCompanion(
      id: id ?? this.id,
      meterTypeId: meterTypeId ?? this.meterTypeId,
      meterTypeName: meterTypeName ?? this.meterTypeName,
      reserveFee: reserveFee ?? this.reserveFee,
      vatPercent: vatPercent ?? this.vatPercent,
      versionHash: versionHash ?? this.versionHash,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (meterTypeId.present) {
      map['meter_type_id'] = Variable<int>(meterTypeId.value);
    }
    if (meterTypeName.present) {
      map['meter_type_name'] = Variable<String>(meterTypeName.value);
    }
    if (reserveFee.present) {
      map['reserve_fee'] = Variable<double>(reserveFee.value);
    }
    if (vatPercent.present) {
      map['vat_percent'] = Variable<double>(vatPercent.value);
    }
    if (versionHash.present) {
      map['version_hash'] = Variable<String>(versionHash.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RateConfigsCompanion(')
          ..write('id: $id, ')
          ..write('meterTypeId: $meterTypeId, ')
          ..write('meterTypeName: $meterTypeName, ')
          ..write('reserveFee: $reserveFee, ')
          ..write('vatPercent: $vatPercent, ')
          ..write('versionHash: $versionHash')
          ..write(')'))
        .toString();
  }
}

class $RateTiersTable extends RateTiers
    with TableInfo<$RateTiersTable, RateTier> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RateTiersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _rateConfigIdMeta = const VerificationMeta(
    'rateConfigId',
  );
  @override
  late final GeneratedColumn<int> rateConfigId = GeneratedColumn<int>(
    'rate_config_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tierOrderMeta = const VerificationMeta(
    'tierOrder',
  );
  @override
  late final GeneratedColumn<int> tierOrder = GeneratedColumn<int>(
    'tier_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _minUnitsMeta = const VerificationMeta(
    'minUnits',
  );
  @override
  late final GeneratedColumn<int> minUnits = GeneratedColumn<int>(
    'min_units',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _maxUnitsMeta = const VerificationMeta(
    'maxUnits',
  );
  @override
  late final GeneratedColumn<int> maxUnits = GeneratedColumn<int>(
    'max_units',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ratePerUnitMeta = const VerificationMeta(
    'ratePerUnit',
  );
  @override
  late final GeneratedColumn<double> ratePerUnit = GeneratedColumn<double>(
    'rate_per_unit',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    rateConfigId,
    tierOrder,
    minUnits,
    maxUnits,
    ratePerUnit,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rate_tiers';
  @override
  VerificationContext validateIntegrity(
    Insertable<RateTier> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('rate_config_id')) {
      context.handle(
        _rateConfigIdMeta,
        rateConfigId.isAcceptableOrUnknown(
          data['rate_config_id']!,
          _rateConfigIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_rateConfigIdMeta);
    }
    if (data.containsKey('tier_order')) {
      context.handle(
        _tierOrderMeta,
        tierOrder.isAcceptableOrUnknown(data['tier_order']!, _tierOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_tierOrderMeta);
    }
    if (data.containsKey('min_units')) {
      context.handle(
        _minUnitsMeta,
        minUnits.isAcceptableOrUnknown(data['min_units']!, _minUnitsMeta),
      );
    } else if (isInserting) {
      context.missing(_minUnitsMeta);
    }
    if (data.containsKey('max_units')) {
      context.handle(
        _maxUnitsMeta,
        maxUnits.isAcceptableOrUnknown(data['max_units']!, _maxUnitsMeta),
      );
    }
    if (data.containsKey('rate_per_unit')) {
      context.handle(
        _ratePerUnitMeta,
        ratePerUnit.isAcceptableOrUnknown(
          data['rate_per_unit']!,
          _ratePerUnitMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_ratePerUnitMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {rateConfigId, tierOrder};
  @override
  RateTier map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RateTier(
      rateConfigId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rate_config_id'],
      )!,
      tierOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tier_order'],
      )!,
      minUnits: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}min_units'],
      )!,
      maxUnits: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}max_units'],
      ),
      ratePerUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}rate_per_unit'],
      )!,
    );
  }

  @override
  $RateTiersTable createAlias(String alias) {
    return $RateTiersTable(attachedDatabase, alias);
  }
}

class RateTier extends DataClass implements Insertable<RateTier> {
  final int rateConfigId;
  final int tierOrder;
  final int minUnits;
  final int? maxUnits;
  final double ratePerUnit;
  const RateTier({
    required this.rateConfigId,
    required this.tierOrder,
    required this.minUnits,
    this.maxUnits,
    required this.ratePerUnit,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['rate_config_id'] = Variable<int>(rateConfigId);
    map['tier_order'] = Variable<int>(tierOrder);
    map['min_units'] = Variable<int>(minUnits);
    if (!nullToAbsent || maxUnits != null) {
      map['max_units'] = Variable<int>(maxUnits);
    }
    map['rate_per_unit'] = Variable<double>(ratePerUnit);
    return map;
  }

  RateTiersCompanion toCompanion(bool nullToAbsent) {
    return RateTiersCompanion(
      rateConfigId: Value(rateConfigId),
      tierOrder: Value(tierOrder),
      minUnits: Value(minUnits),
      maxUnits: maxUnits == null && nullToAbsent
          ? const Value.absent()
          : Value(maxUnits),
      ratePerUnit: Value(ratePerUnit),
    );
  }

  factory RateTier.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RateTier(
      rateConfigId: serializer.fromJson<int>(json['rateConfigId']),
      tierOrder: serializer.fromJson<int>(json['tierOrder']),
      minUnits: serializer.fromJson<int>(json['minUnits']),
      maxUnits: serializer.fromJson<int?>(json['maxUnits']),
      ratePerUnit: serializer.fromJson<double>(json['ratePerUnit']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'rateConfigId': serializer.toJson<int>(rateConfigId),
      'tierOrder': serializer.toJson<int>(tierOrder),
      'minUnits': serializer.toJson<int>(minUnits),
      'maxUnits': serializer.toJson<int?>(maxUnits),
      'ratePerUnit': serializer.toJson<double>(ratePerUnit),
    };
  }

  RateTier copyWith({
    int? rateConfigId,
    int? tierOrder,
    int? minUnits,
    Value<int?> maxUnits = const Value.absent(),
    double? ratePerUnit,
  }) => RateTier(
    rateConfigId: rateConfigId ?? this.rateConfigId,
    tierOrder: tierOrder ?? this.tierOrder,
    minUnits: minUnits ?? this.minUnits,
    maxUnits: maxUnits.present ? maxUnits.value : this.maxUnits,
    ratePerUnit: ratePerUnit ?? this.ratePerUnit,
  );
  RateTier copyWithCompanion(RateTiersCompanion data) {
    return RateTier(
      rateConfigId: data.rateConfigId.present
          ? data.rateConfigId.value
          : this.rateConfigId,
      tierOrder: data.tierOrder.present ? data.tierOrder.value : this.tierOrder,
      minUnits: data.minUnits.present ? data.minUnits.value : this.minUnits,
      maxUnits: data.maxUnits.present ? data.maxUnits.value : this.maxUnits,
      ratePerUnit: data.ratePerUnit.present
          ? data.ratePerUnit.value
          : this.ratePerUnit,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RateTier(')
          ..write('rateConfigId: $rateConfigId, ')
          ..write('tierOrder: $tierOrder, ')
          ..write('minUnits: $minUnits, ')
          ..write('maxUnits: $maxUnits, ')
          ..write('ratePerUnit: $ratePerUnit')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(rateConfigId, tierOrder, minUnits, maxUnits, ratePerUnit);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RateTier &&
          other.rateConfigId == this.rateConfigId &&
          other.tierOrder == this.tierOrder &&
          other.minUnits == this.minUnits &&
          other.maxUnits == this.maxUnits &&
          other.ratePerUnit == this.ratePerUnit);
}

class RateTiersCompanion extends UpdateCompanion<RateTier> {
  final Value<int> rateConfigId;
  final Value<int> tierOrder;
  final Value<int> minUnits;
  final Value<int?> maxUnits;
  final Value<double> ratePerUnit;
  final Value<int> rowid;
  const RateTiersCompanion({
    this.rateConfigId = const Value.absent(),
    this.tierOrder = const Value.absent(),
    this.minUnits = const Value.absent(),
    this.maxUnits = const Value.absent(),
    this.ratePerUnit = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RateTiersCompanion.insert({
    required int rateConfigId,
    required int tierOrder,
    required int minUnits,
    this.maxUnits = const Value.absent(),
    required double ratePerUnit,
    this.rowid = const Value.absent(),
  }) : rateConfigId = Value(rateConfigId),
       tierOrder = Value(tierOrder),
       minUnits = Value(minUnits),
       ratePerUnit = Value(ratePerUnit);
  static Insertable<RateTier> custom({
    Expression<int>? rateConfigId,
    Expression<int>? tierOrder,
    Expression<int>? minUnits,
    Expression<int>? maxUnits,
    Expression<double>? ratePerUnit,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (rateConfigId != null) 'rate_config_id': rateConfigId,
      if (tierOrder != null) 'tier_order': tierOrder,
      if (minUnits != null) 'min_units': minUnits,
      if (maxUnits != null) 'max_units': maxUnits,
      if (ratePerUnit != null) 'rate_per_unit': ratePerUnit,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RateTiersCompanion copyWith({
    Value<int>? rateConfigId,
    Value<int>? tierOrder,
    Value<int>? minUnits,
    Value<int?>? maxUnits,
    Value<double>? ratePerUnit,
    Value<int>? rowid,
  }) {
    return RateTiersCompanion(
      rateConfigId: rateConfigId ?? this.rateConfigId,
      tierOrder: tierOrder ?? this.tierOrder,
      minUnits: minUnits ?? this.minUnits,
      maxUnits: maxUnits ?? this.maxUnits,
      ratePerUnit: ratePerUnit ?? this.ratePerUnit,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (rateConfigId.present) {
      map['rate_config_id'] = Variable<int>(rateConfigId.value);
    }
    if (tierOrder.present) {
      map['tier_order'] = Variable<int>(tierOrder.value);
    }
    if (minUnits.present) {
      map['min_units'] = Variable<int>(minUnits.value);
    }
    if (maxUnits.present) {
      map['max_units'] = Variable<int>(maxUnits.value);
    }
    if (ratePerUnit.present) {
      map['rate_per_unit'] = Variable<double>(ratePerUnit.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RateTiersCompanion(')
          ..write('rateConfigId: $rateConfigId, ')
          ..write('tierOrder: $tierOrder, ')
          ..write('minUnits: $minUnits, ')
          ..write('maxUnits: $maxUnits, ')
          ..write('ratePerUnit: $ratePerUnit, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MeterRoutesTable extends MeterRoutes
    with TableInfo<$MeterRoutesTable, MeterRoute> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MeterRoutesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _orgIdMeta = const VerificationMeta('orgId');
  @override
  late final GeneratedColumn<int> orgId = GeneratedColumn<int>(
    'org_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _staffIdMeta = const VerificationMeta(
    'staffId',
  );
  @override
  late final GeneratedColumn<int> staffId = GeneratedColumn<int>(
    'staff_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, orgId, name, staffId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'routes';
  @override
  VerificationContext validateIntegrity(
    Insertable<MeterRoute> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('org_id')) {
      context.handle(
        _orgIdMeta,
        orgId.isAcceptableOrUnknown(data['org_id']!, _orgIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('staff_id')) {
      context.handle(
        _staffIdMeta,
        staffId.isAcceptableOrUnknown(data['staff_id']!, _staffIdMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MeterRoute map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MeterRoute(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      orgId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}org_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      staffId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}staff_id'],
      ),
    );
  }

  @override
  $MeterRoutesTable createAlias(String alias) {
    return $MeterRoutesTable(attachedDatabase, alias);
  }
}

class MeterRoute extends DataClass implements Insertable<MeterRoute> {
  final int id;
  final int orgId;
  final String name;
  final int? staffId;
  const MeterRoute({
    required this.id,
    required this.orgId,
    required this.name,
    this.staffId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['org_id'] = Variable<int>(orgId);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || staffId != null) {
      map['staff_id'] = Variable<int>(staffId);
    }
    return map;
  }

  MeterRoutesCompanion toCompanion(bool nullToAbsent) {
    return MeterRoutesCompanion(
      id: Value(id),
      orgId: Value(orgId),
      name: Value(name),
      staffId: staffId == null && nullToAbsent
          ? const Value.absent()
          : Value(staffId),
    );
  }

  factory MeterRoute.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MeterRoute(
      id: serializer.fromJson<int>(json['id']),
      orgId: serializer.fromJson<int>(json['orgId']),
      name: serializer.fromJson<String>(json['name']),
      staffId: serializer.fromJson<int?>(json['staffId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'orgId': serializer.toJson<int>(orgId),
      'name': serializer.toJson<String>(name),
      'staffId': serializer.toJson<int?>(staffId),
    };
  }

  MeterRoute copyWith({
    int? id,
    int? orgId,
    String? name,
    Value<int?> staffId = const Value.absent(),
  }) => MeterRoute(
    id: id ?? this.id,
    orgId: orgId ?? this.orgId,
    name: name ?? this.name,
    staffId: staffId.present ? staffId.value : this.staffId,
  );
  MeterRoute copyWithCompanion(MeterRoutesCompanion data) {
    return MeterRoute(
      id: data.id.present ? data.id.value : this.id,
      orgId: data.orgId.present ? data.orgId.value : this.orgId,
      name: data.name.present ? data.name.value : this.name,
      staffId: data.staffId.present ? data.staffId.value : this.staffId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MeterRoute(')
          ..write('id: $id, ')
          ..write('orgId: $orgId, ')
          ..write('name: $name, ')
          ..write('staffId: $staffId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, orgId, name, staffId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MeterRoute &&
          other.id == this.id &&
          other.orgId == this.orgId &&
          other.name == this.name &&
          other.staffId == this.staffId);
}

class MeterRoutesCompanion extends UpdateCompanion<MeterRoute> {
  final Value<int> id;
  final Value<int> orgId;
  final Value<String> name;
  final Value<int?> staffId;
  const MeterRoutesCompanion({
    this.id = const Value.absent(),
    this.orgId = const Value.absent(),
    this.name = const Value.absent(),
    this.staffId = const Value.absent(),
  });
  MeterRoutesCompanion.insert({
    this.id = const Value.absent(),
    this.orgId = const Value.absent(),
    required String name,
    this.staffId = const Value.absent(),
  }) : name = Value(name);
  static Insertable<MeterRoute> custom({
    Expression<int>? id,
    Expression<int>? orgId,
    Expression<String>? name,
    Expression<int>? staffId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (orgId != null) 'org_id': orgId,
      if (name != null) 'name': name,
      if (staffId != null) 'staff_id': staffId,
    });
  }

  MeterRoutesCompanion copyWith({
    Value<int>? id,
    Value<int>? orgId,
    Value<String>? name,
    Value<int?>? staffId,
  }) {
    return MeterRoutesCompanion(
      id: id ?? this.id,
      orgId: orgId ?? this.orgId,
      name: name ?? this.name,
      staffId: staffId ?? this.staffId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (orgId.present) {
      map['org_id'] = Variable<int>(orgId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (staffId.present) {
      map['staff_id'] = Variable<int>(staffId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MeterRoutesCompanion(')
          ..write('id: $id, ')
          ..write('orgId: $orgId, ')
          ..write('name: $name, ')
          ..write('staffId: $staffId')
          ..write(')'))
        .toString();
  }
}

class $MetersTable extends Meters with TableInfo<$MetersTable, Meter> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MetersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _meterIdMeta = const VerificationMeta(
    'meterId',
  );
  @override
  late final GeneratedColumn<int> meterId = GeneratedColumn<int>(
    'meter_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _orgIdMeta = const VerificationMeta('orgId');
  @override
  late final GeneratedColumn<int> orgId = GeneratedColumn<int>(
    'org_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _homeownerNameMeta = const VerificationMeta(
    'homeownerName',
  );
  @override
  late final GeneratedColumn<String> homeownerName = GeneratedColumn<String>(
    'homeowner_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _houseNoMeta = const VerificationMeta(
    'houseNo',
  );
  @override
  late final GeneratedColumn<String> houseNo = GeneratedColumn<String>(
    'house_no',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _meternumberMeta = const VerificationMeta(
    'meternumber',
  );
  @override
  late final GeneratedColumn<String> meternumber = GeneratedColumn<String>(
    'meternumber',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _zoneIdMeta = const VerificationMeta('zoneId');
  @override
  late final GeneratedColumn<int> zoneId = GeneratedColumn<int>(
    'zone_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _zoneNameMeta = const VerificationMeta(
    'zoneName',
  );
  @override
  late final GeneratedColumn<String> zoneName = GeneratedColumn<String>(
    'zone_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subzoneNameMeta = const VerificationMeta(
    'subzoneName',
  );
  @override
  late final GeneratedColumn<String> subzoneName = GeneratedColumn<String>(
    'subzone_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _routeIdMeta = const VerificationMeta(
    'routeId',
  );
  @override
  late final GeneratedColumn<int> routeId = GeneratedColumn<int>(
    'route_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _metertypeIdMeta = const VerificationMeta(
    'metertypeId',
  );
  @override
  late final GeneratedColumn<int> metertypeId = GeneratedColumn<int>(
    'metertype_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cutmeterMeta = const VerificationMeta(
    'cutmeter',
  );
  @override
  late final GeneratedColumn<String> cutmeter = GeneratedColumn<String>(
    'cutmeter',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _lastMeterRecordingMeta =
      const VerificationMeta('lastMeterRecording');
  @override
  late final GeneratedColumn<double> lastMeterRecording =
      GeneratedColumn<double>(
        'last_meter_recording',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _homeownerAvatarUrlMeta =
      const VerificationMeta('homeownerAvatarUrl');
  @override
  late final GeneratedColumn<String> homeownerAvatarUrl =
      GeneratedColumn<String>(
        'homeowner_avatar_url',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant(''),
      );
  static const VerificationMeta _searchTextMeta = const VerificationMeta(
    'searchText',
  );
  @override
  late final GeneratedColumn<String> searchText = GeneratedColumn<String>(
    'search_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    meterId,
    orgId,
    homeownerName,
    houseNo,
    meternumber,
    zoneId,
    zoneName,
    subzoneName,
    routeId,
    metertypeId,
    status,
    cutmeter,
    lastMeterRecording,
    homeownerAvatarUrl,
    searchText,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meters';
  @override
  VerificationContext validateIntegrity(
    Insertable<Meter> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('meter_id')) {
      context.handle(
        _meterIdMeta,
        meterId.isAcceptableOrUnknown(data['meter_id']!, _meterIdMeta),
      );
    }
    if (data.containsKey('org_id')) {
      context.handle(
        _orgIdMeta,
        orgId.isAcceptableOrUnknown(data['org_id']!, _orgIdMeta),
      );
    }
    if (data.containsKey('homeowner_name')) {
      context.handle(
        _homeownerNameMeta,
        homeownerName.isAcceptableOrUnknown(
          data['homeowner_name']!,
          _homeownerNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_homeownerNameMeta);
    }
    if (data.containsKey('house_no')) {
      context.handle(
        _houseNoMeta,
        houseNo.isAcceptableOrUnknown(data['house_no']!, _houseNoMeta),
      );
    } else if (isInserting) {
      context.missing(_houseNoMeta);
    }
    if (data.containsKey('meternumber')) {
      context.handle(
        _meternumberMeta,
        meternumber.isAcceptableOrUnknown(
          data['meternumber']!,
          _meternumberMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_meternumberMeta);
    }
    if (data.containsKey('zone_id')) {
      context.handle(
        _zoneIdMeta,
        zoneId.isAcceptableOrUnknown(data['zone_id']!, _zoneIdMeta),
      );
    } else if (isInserting) {
      context.missing(_zoneIdMeta);
    }
    if (data.containsKey('zone_name')) {
      context.handle(
        _zoneNameMeta,
        zoneName.isAcceptableOrUnknown(data['zone_name']!, _zoneNameMeta),
      );
    } else if (isInserting) {
      context.missing(_zoneNameMeta);
    }
    if (data.containsKey('subzone_name')) {
      context.handle(
        _subzoneNameMeta,
        subzoneName.isAcceptableOrUnknown(
          data['subzone_name']!,
          _subzoneNameMeta,
        ),
      );
    }
    if (data.containsKey('route_id')) {
      context.handle(
        _routeIdMeta,
        routeId.isAcceptableOrUnknown(data['route_id']!, _routeIdMeta),
      );
    }
    if (data.containsKey('metertype_id')) {
      context.handle(
        _metertypeIdMeta,
        metertypeId.isAcceptableOrUnknown(
          data['metertype_id']!,
          _metertypeIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_metertypeIdMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('cutmeter')) {
      context.handle(
        _cutmeterMeta,
        cutmeter.isAcceptableOrUnknown(data['cutmeter']!, _cutmeterMeta),
      );
    }
    if (data.containsKey('last_meter_recording')) {
      context.handle(
        _lastMeterRecordingMeta,
        lastMeterRecording.isAcceptableOrUnknown(
          data['last_meter_recording']!,
          _lastMeterRecordingMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastMeterRecordingMeta);
    }
    if (data.containsKey('homeowner_avatar_url')) {
      context.handle(
        _homeownerAvatarUrlMeta,
        homeownerAvatarUrl.isAcceptableOrUnknown(
          data['homeowner_avatar_url']!,
          _homeownerAvatarUrlMeta,
        ),
      );
    }
    if (data.containsKey('search_text')) {
      context.handle(
        _searchTextMeta,
        searchText.isAcceptableOrUnknown(data['search_text']!, _searchTextMeta),
      );
    } else if (isInserting) {
      context.missing(_searchTextMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {meterId};
  @override
  Meter map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Meter(
      meterId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}meter_id'],
      )!,
      orgId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}org_id'],
      )!,
      homeownerName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}homeowner_name'],
      )!,
      houseNo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}house_no'],
      )!,
      meternumber: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meternumber'],
      )!,
      zoneId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}zone_id'],
      )!,
      zoneName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}zone_name'],
      )!,
      subzoneName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subzone_name'],
      )!,
      routeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}route_id'],
      ),
      metertypeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}metertype_id'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      cutmeter: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cutmeter'],
      )!,
      lastMeterRecording: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}last_meter_recording'],
      )!,
      homeownerAvatarUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}homeowner_avatar_url'],
      )!,
      searchText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}search_text'],
      )!,
    );
  }

  @override
  $MetersTable createAlias(String alias) {
    return $MetersTable(attachedDatabase, alias);
  }
}

class Meter extends DataClass implements Insertable<Meter> {
  final int meterId;
  final int orgId;
  final String homeownerName;
  final String houseNo;
  final String meternumber;
  final int zoneId;
  final String zoneName;
  final String subzoneName;
  final int? routeId;
  final int metertypeId;
  final String status;
  final String cutmeter;
  final double lastMeterRecording;
  final String homeownerAvatarUrl;
  final String searchText;
  const Meter({
    required this.meterId,
    required this.orgId,
    required this.homeownerName,
    required this.houseNo,
    required this.meternumber,
    required this.zoneId,
    required this.zoneName,
    required this.subzoneName,
    this.routeId,
    required this.metertypeId,
    required this.status,
    required this.cutmeter,
    required this.lastMeterRecording,
    required this.homeownerAvatarUrl,
    required this.searchText,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['meter_id'] = Variable<int>(meterId);
    map['org_id'] = Variable<int>(orgId);
    map['homeowner_name'] = Variable<String>(homeownerName);
    map['house_no'] = Variable<String>(houseNo);
    map['meternumber'] = Variable<String>(meternumber);
    map['zone_id'] = Variable<int>(zoneId);
    map['zone_name'] = Variable<String>(zoneName);
    map['subzone_name'] = Variable<String>(subzoneName);
    if (!nullToAbsent || routeId != null) {
      map['route_id'] = Variable<int>(routeId);
    }
    map['metertype_id'] = Variable<int>(metertypeId);
    map['status'] = Variable<String>(status);
    map['cutmeter'] = Variable<String>(cutmeter);
    map['last_meter_recording'] = Variable<double>(lastMeterRecording);
    map['homeowner_avatar_url'] = Variable<String>(homeownerAvatarUrl);
    map['search_text'] = Variable<String>(searchText);
    return map;
  }

  MetersCompanion toCompanion(bool nullToAbsent) {
    return MetersCompanion(
      meterId: Value(meterId),
      orgId: Value(orgId),
      homeownerName: Value(homeownerName),
      houseNo: Value(houseNo),
      meternumber: Value(meternumber),
      zoneId: Value(zoneId),
      zoneName: Value(zoneName),
      subzoneName: Value(subzoneName),
      routeId: routeId == null && nullToAbsent
          ? const Value.absent()
          : Value(routeId),
      metertypeId: Value(metertypeId),
      status: Value(status),
      cutmeter: Value(cutmeter),
      lastMeterRecording: Value(lastMeterRecording),
      homeownerAvatarUrl: Value(homeownerAvatarUrl),
      searchText: Value(searchText),
    );
  }

  factory Meter.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Meter(
      meterId: serializer.fromJson<int>(json['meterId']),
      orgId: serializer.fromJson<int>(json['orgId']),
      homeownerName: serializer.fromJson<String>(json['homeownerName']),
      houseNo: serializer.fromJson<String>(json['houseNo']),
      meternumber: serializer.fromJson<String>(json['meternumber']),
      zoneId: serializer.fromJson<int>(json['zoneId']),
      zoneName: serializer.fromJson<String>(json['zoneName']),
      subzoneName: serializer.fromJson<String>(json['subzoneName']),
      routeId: serializer.fromJson<int?>(json['routeId']),
      metertypeId: serializer.fromJson<int>(json['metertypeId']),
      status: serializer.fromJson<String>(json['status']),
      cutmeter: serializer.fromJson<String>(json['cutmeter']),
      lastMeterRecording: serializer.fromJson<double>(
        json['lastMeterRecording'],
      ),
      homeownerAvatarUrl: serializer.fromJson<String>(
        json['homeownerAvatarUrl'],
      ),
      searchText: serializer.fromJson<String>(json['searchText']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'meterId': serializer.toJson<int>(meterId),
      'orgId': serializer.toJson<int>(orgId),
      'homeownerName': serializer.toJson<String>(homeownerName),
      'houseNo': serializer.toJson<String>(houseNo),
      'meternumber': serializer.toJson<String>(meternumber),
      'zoneId': serializer.toJson<int>(zoneId),
      'zoneName': serializer.toJson<String>(zoneName),
      'subzoneName': serializer.toJson<String>(subzoneName),
      'routeId': serializer.toJson<int?>(routeId),
      'metertypeId': serializer.toJson<int>(metertypeId),
      'status': serializer.toJson<String>(status),
      'cutmeter': serializer.toJson<String>(cutmeter),
      'lastMeterRecording': serializer.toJson<double>(lastMeterRecording),
      'homeownerAvatarUrl': serializer.toJson<String>(homeownerAvatarUrl),
      'searchText': serializer.toJson<String>(searchText),
    };
  }

  Meter copyWith({
    int? meterId,
    int? orgId,
    String? homeownerName,
    String? houseNo,
    String? meternumber,
    int? zoneId,
    String? zoneName,
    String? subzoneName,
    Value<int?> routeId = const Value.absent(),
    int? metertypeId,
    String? status,
    String? cutmeter,
    double? lastMeterRecording,
    String? homeownerAvatarUrl,
    String? searchText,
  }) => Meter(
    meterId: meterId ?? this.meterId,
    orgId: orgId ?? this.orgId,
    homeownerName: homeownerName ?? this.homeownerName,
    houseNo: houseNo ?? this.houseNo,
    meternumber: meternumber ?? this.meternumber,
    zoneId: zoneId ?? this.zoneId,
    zoneName: zoneName ?? this.zoneName,
    subzoneName: subzoneName ?? this.subzoneName,
    routeId: routeId.present ? routeId.value : this.routeId,
    metertypeId: metertypeId ?? this.metertypeId,
    status: status ?? this.status,
    cutmeter: cutmeter ?? this.cutmeter,
    lastMeterRecording: lastMeterRecording ?? this.lastMeterRecording,
    homeownerAvatarUrl: homeownerAvatarUrl ?? this.homeownerAvatarUrl,
    searchText: searchText ?? this.searchText,
  );
  Meter copyWithCompanion(MetersCompanion data) {
    return Meter(
      meterId: data.meterId.present ? data.meterId.value : this.meterId,
      orgId: data.orgId.present ? data.orgId.value : this.orgId,
      homeownerName: data.homeownerName.present
          ? data.homeownerName.value
          : this.homeownerName,
      houseNo: data.houseNo.present ? data.houseNo.value : this.houseNo,
      meternumber: data.meternumber.present
          ? data.meternumber.value
          : this.meternumber,
      zoneId: data.zoneId.present ? data.zoneId.value : this.zoneId,
      zoneName: data.zoneName.present ? data.zoneName.value : this.zoneName,
      subzoneName: data.subzoneName.present
          ? data.subzoneName.value
          : this.subzoneName,
      routeId: data.routeId.present ? data.routeId.value : this.routeId,
      metertypeId: data.metertypeId.present
          ? data.metertypeId.value
          : this.metertypeId,
      status: data.status.present ? data.status.value : this.status,
      cutmeter: data.cutmeter.present ? data.cutmeter.value : this.cutmeter,
      lastMeterRecording: data.lastMeterRecording.present
          ? data.lastMeterRecording.value
          : this.lastMeterRecording,
      homeownerAvatarUrl: data.homeownerAvatarUrl.present
          ? data.homeownerAvatarUrl.value
          : this.homeownerAvatarUrl,
      searchText: data.searchText.present
          ? data.searchText.value
          : this.searchText,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Meter(')
          ..write('meterId: $meterId, ')
          ..write('orgId: $orgId, ')
          ..write('homeownerName: $homeownerName, ')
          ..write('houseNo: $houseNo, ')
          ..write('meternumber: $meternumber, ')
          ..write('zoneId: $zoneId, ')
          ..write('zoneName: $zoneName, ')
          ..write('subzoneName: $subzoneName, ')
          ..write('routeId: $routeId, ')
          ..write('metertypeId: $metertypeId, ')
          ..write('status: $status, ')
          ..write('cutmeter: $cutmeter, ')
          ..write('lastMeterRecording: $lastMeterRecording, ')
          ..write('homeownerAvatarUrl: $homeownerAvatarUrl, ')
          ..write('searchText: $searchText')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    meterId,
    orgId,
    homeownerName,
    houseNo,
    meternumber,
    zoneId,
    zoneName,
    subzoneName,
    routeId,
    metertypeId,
    status,
    cutmeter,
    lastMeterRecording,
    homeownerAvatarUrl,
    searchText,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Meter &&
          other.meterId == this.meterId &&
          other.orgId == this.orgId &&
          other.homeownerName == this.homeownerName &&
          other.houseNo == this.houseNo &&
          other.meternumber == this.meternumber &&
          other.zoneId == this.zoneId &&
          other.zoneName == this.zoneName &&
          other.subzoneName == this.subzoneName &&
          other.routeId == this.routeId &&
          other.metertypeId == this.metertypeId &&
          other.status == this.status &&
          other.cutmeter == this.cutmeter &&
          other.lastMeterRecording == this.lastMeterRecording &&
          other.homeownerAvatarUrl == this.homeownerAvatarUrl &&
          other.searchText == this.searchText);
}

class MetersCompanion extends UpdateCompanion<Meter> {
  final Value<int> meterId;
  final Value<int> orgId;
  final Value<String> homeownerName;
  final Value<String> houseNo;
  final Value<String> meternumber;
  final Value<int> zoneId;
  final Value<String> zoneName;
  final Value<String> subzoneName;
  final Value<int?> routeId;
  final Value<int> metertypeId;
  final Value<String> status;
  final Value<String> cutmeter;
  final Value<double> lastMeterRecording;
  final Value<String> homeownerAvatarUrl;
  final Value<String> searchText;
  const MetersCompanion({
    this.meterId = const Value.absent(),
    this.orgId = const Value.absent(),
    this.homeownerName = const Value.absent(),
    this.houseNo = const Value.absent(),
    this.meternumber = const Value.absent(),
    this.zoneId = const Value.absent(),
    this.zoneName = const Value.absent(),
    this.subzoneName = const Value.absent(),
    this.routeId = const Value.absent(),
    this.metertypeId = const Value.absent(),
    this.status = const Value.absent(),
    this.cutmeter = const Value.absent(),
    this.lastMeterRecording = const Value.absent(),
    this.homeownerAvatarUrl = const Value.absent(),
    this.searchText = const Value.absent(),
  });
  MetersCompanion.insert({
    this.meterId = const Value.absent(),
    this.orgId = const Value.absent(),
    required String homeownerName,
    required String houseNo,
    required String meternumber,
    required int zoneId,
    required String zoneName,
    this.subzoneName = const Value.absent(),
    this.routeId = const Value.absent(),
    required int metertypeId,
    required String status,
    this.cutmeter = const Value.absent(),
    required double lastMeterRecording,
    this.homeownerAvatarUrl = const Value.absent(),
    required String searchText,
  }) : homeownerName = Value(homeownerName),
       houseNo = Value(houseNo),
       meternumber = Value(meternumber),
       zoneId = Value(zoneId),
       zoneName = Value(zoneName),
       metertypeId = Value(metertypeId),
       status = Value(status),
       lastMeterRecording = Value(lastMeterRecording),
       searchText = Value(searchText);
  static Insertable<Meter> custom({
    Expression<int>? meterId,
    Expression<int>? orgId,
    Expression<String>? homeownerName,
    Expression<String>? houseNo,
    Expression<String>? meternumber,
    Expression<int>? zoneId,
    Expression<String>? zoneName,
    Expression<String>? subzoneName,
    Expression<int>? routeId,
    Expression<int>? metertypeId,
    Expression<String>? status,
    Expression<String>? cutmeter,
    Expression<double>? lastMeterRecording,
    Expression<String>? homeownerAvatarUrl,
    Expression<String>? searchText,
  }) {
    return RawValuesInsertable({
      if (meterId != null) 'meter_id': meterId,
      if (orgId != null) 'org_id': orgId,
      if (homeownerName != null) 'homeowner_name': homeownerName,
      if (houseNo != null) 'house_no': houseNo,
      if (meternumber != null) 'meternumber': meternumber,
      if (zoneId != null) 'zone_id': zoneId,
      if (zoneName != null) 'zone_name': zoneName,
      if (subzoneName != null) 'subzone_name': subzoneName,
      if (routeId != null) 'route_id': routeId,
      if (metertypeId != null) 'metertype_id': metertypeId,
      if (status != null) 'status': status,
      if (cutmeter != null) 'cutmeter': cutmeter,
      if (lastMeterRecording != null)
        'last_meter_recording': lastMeterRecording,
      if (homeownerAvatarUrl != null)
        'homeowner_avatar_url': homeownerAvatarUrl,
      if (searchText != null) 'search_text': searchText,
    });
  }

  MetersCompanion copyWith({
    Value<int>? meterId,
    Value<int>? orgId,
    Value<String>? homeownerName,
    Value<String>? houseNo,
    Value<String>? meternumber,
    Value<int>? zoneId,
    Value<String>? zoneName,
    Value<String>? subzoneName,
    Value<int?>? routeId,
    Value<int>? metertypeId,
    Value<String>? status,
    Value<String>? cutmeter,
    Value<double>? lastMeterRecording,
    Value<String>? homeownerAvatarUrl,
    Value<String>? searchText,
  }) {
    return MetersCompanion(
      meterId: meterId ?? this.meterId,
      orgId: orgId ?? this.orgId,
      homeownerName: homeownerName ?? this.homeownerName,
      houseNo: houseNo ?? this.houseNo,
      meternumber: meternumber ?? this.meternumber,
      zoneId: zoneId ?? this.zoneId,
      zoneName: zoneName ?? this.zoneName,
      subzoneName: subzoneName ?? this.subzoneName,
      routeId: routeId ?? this.routeId,
      metertypeId: metertypeId ?? this.metertypeId,
      status: status ?? this.status,
      cutmeter: cutmeter ?? this.cutmeter,
      lastMeterRecording: lastMeterRecording ?? this.lastMeterRecording,
      homeownerAvatarUrl: homeownerAvatarUrl ?? this.homeownerAvatarUrl,
      searchText: searchText ?? this.searchText,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (meterId.present) {
      map['meter_id'] = Variable<int>(meterId.value);
    }
    if (orgId.present) {
      map['org_id'] = Variable<int>(orgId.value);
    }
    if (homeownerName.present) {
      map['homeowner_name'] = Variable<String>(homeownerName.value);
    }
    if (houseNo.present) {
      map['house_no'] = Variable<String>(houseNo.value);
    }
    if (meternumber.present) {
      map['meternumber'] = Variable<String>(meternumber.value);
    }
    if (zoneId.present) {
      map['zone_id'] = Variable<int>(zoneId.value);
    }
    if (zoneName.present) {
      map['zone_name'] = Variable<String>(zoneName.value);
    }
    if (subzoneName.present) {
      map['subzone_name'] = Variable<String>(subzoneName.value);
    }
    if (routeId.present) {
      map['route_id'] = Variable<int>(routeId.value);
    }
    if (metertypeId.present) {
      map['metertype_id'] = Variable<int>(metertypeId.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (cutmeter.present) {
      map['cutmeter'] = Variable<String>(cutmeter.value);
    }
    if (lastMeterRecording.present) {
      map['last_meter_recording'] = Variable<double>(lastMeterRecording.value);
    }
    if (homeownerAvatarUrl.present) {
      map['homeowner_avatar_url'] = Variable<String>(homeownerAvatarUrl.value);
    }
    if (searchText.present) {
      map['search_text'] = Variable<String>(searchText.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetersCompanion(')
          ..write('meterId: $meterId, ')
          ..write('orgId: $orgId, ')
          ..write('homeownerName: $homeownerName, ')
          ..write('houseNo: $houseNo, ')
          ..write('meternumber: $meternumber, ')
          ..write('zoneId: $zoneId, ')
          ..write('zoneName: $zoneName, ')
          ..write('subzoneName: $subzoneName, ')
          ..write('routeId: $routeId, ')
          ..write('metertypeId: $metertypeId, ')
          ..write('status: $status, ')
          ..write('cutmeter: $cutmeter, ')
          ..write('lastMeterRecording: $lastMeterRecording, ')
          ..write('homeownerAvatarUrl: $homeownerAvatarUrl, ')
          ..write('searchText: $searchText')
          ..write(')'))
        .toString();
  }
}

class $ReadingsTable extends Readings with TableInfo<$ReadingsTable, Reading> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _clientReadingIdMeta = const VerificationMeta(
    'clientReadingId',
  );
  @override
  late final GeneratedColumn<String> clientReadingId = GeneratedColumn<String>(
    'client_reading_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _meterIdMeta = const VerificationMeta(
    'meterId',
  );
  @override
  late final GeneratedColumn<int> meterId = GeneratedColumn<int>(
    'meter_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _periodIdMeta = const VerificationMeta(
    'periodId',
  );
  @override
  late final GeneratedColumn<int> periodId = GeneratedColumn<int>(
    'period_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _invNoMeta = const VerificationMeta('invNo');
  @override
  late final GeneratedColumn<String> invNo = GeneratedColumn<String>(
    'inv_no',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _lastMeterMeta = const VerificationMeta(
    'lastMeter',
  );
  @override
  late final GeneratedColumn<double> lastMeter = GeneratedColumn<double>(
    'last_meter',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currentMeterMeta = const VerificationMeta(
    'currentMeter',
  );
  @override
  late final GeneratedColumn<double> currentMeter = GeneratedColumn<double>(
    'current_meter',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _waterUsedMeta = const VerificationMeta(
    'waterUsed',
  );
  @override
  late final GeneratedColumn<double> waterUsed = GeneratedColumn<double>(
    'water_used',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _waterChargeMeta = const VerificationMeta(
    'waterCharge',
  );
  @override
  late final GeneratedColumn<double> waterCharge = GeneratedColumn<double>(
    'water_charge',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reserveFeeMeta = const VerificationMeta(
    'reserveFee',
  );
  @override
  late final GeneratedColumn<double> reserveFee = GeneratedColumn<double>(
    'reserve_fee',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _vatAmountMeta = const VerificationMeta(
    'vatAmount',
  );
  @override
  late final GeneratedColumn<double> vatAmount = GeneratedColumn<double>(
    'vat_amount',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _totalPaidMeta = const VerificationMeta(
    'totalPaid',
  );
  @override
  late final GeneratedColumn<double> totalPaid = GeneratedColumn<double>(
    'total_paid',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rateVersionHashMeta = const VerificationMeta(
    'rateVersionHash',
  );
  @override
  late final GeneratedColumn<String> rateVersionHash = GeneratedColumn<String>(
    'rate_version_hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _photoLocalPathMeta = const VerificationMeta(
    'photoLocalPath',
  );
  @override
  late final GeneratedColumn<String> photoLocalPath = GeneratedColumn<String>(
    'photo_local_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _photoRemoteUrlMeta = const VerificationMeta(
    'photoRemoteUrl',
  );
  @override
  late final GeneratedColumn<String> photoRemoteUrl = GeneratedColumn<String>(
    'photo_remote_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _photoStatusMeta = const VerificationMeta(
    'photoStatus',
  );
  @override
  late final GeneratedColumn<String> photoStatus = GeneratedColumn<String>(
    'photo_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('none'),
  );
  static const VerificationMeta _ocrTextMeta = const VerificationMeta(
    'ocrText',
  );
  @override
  late final GeneratedColumn<String> ocrText = GeneratedColumn<String>(
    'ocr_text',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ocrConfidenceMeta = const VerificationMeta(
    'ocrConfidence',
  );
  @override
  late final GeneratedColumn<double> ocrConfidence = GeneratedColumn<double>(
    'ocr_confidence',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recordedAtMeta = const VerificationMeta(
    'recordedAt',
  );
  @override
  late final GeneratedColumn<DateTime> recordedAt = GeneratedColumn<DateTime>(
    'recorded_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordedByMeta = const VerificationMeta(
    'recordedBy',
  );
  @override
  late final GeneratedColumn<String> recordedBy = GeneratedColumn<String>(
    'recorded_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _syncStatusMeta = const VerificationMeta(
    'syncStatus',
  );
  @override
  late final GeneratedColumn<String> syncStatus = GeneratedColumn<String>(
    'sync_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _syncAttemptsMeta = const VerificationMeta(
    'syncAttempts',
  );
  @override
  late final GeneratedColumn<int> syncAttempts = GeneratedColumn<int>(
    'sync_attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverInvoiceIdMeta = const VerificationMeta(
    'serverInvoiceId',
  );
  @override
  late final GeneratedColumn<int> serverInvoiceId = GeneratedColumn<int>(
    'server_invoice_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverTotalMeta = const VerificationMeta(
    'serverTotal',
  );
  @override
  late final GeneratedColumn<double> serverTotal = GeneratedColumn<double>(
    'server_total',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _printedCountMeta = const VerificationMeta(
    'printedCount',
  );
  @override
  late final GeneratedColumn<int> printedCount = GeneratedColumn<int>(
    'printed_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastPrintedAtMeta = const VerificationMeta(
    'lastPrintedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastPrintedAt =
      GeneratedColumn<DateTime>(
        'last_printed_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    clientReadingId,
    meterId,
    periodId,
    invNo,
    lastMeter,
    currentMeter,
    waterUsed,
    waterCharge,
    reserveFee,
    vatAmount,
    totalPaid,
    rateVersionHash,
    photoLocalPath,
    photoRemoteUrl,
    photoStatus,
    ocrText,
    ocrConfidence,
    recordedAt,
    recordedBy,
    syncStatus,
    syncAttempts,
    lastError,
    serverInvoiceId,
    serverTotal,
    printedCount,
    lastPrintedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'readings';
  @override
  VerificationContext validateIntegrity(
    Insertable<Reading> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('client_reading_id')) {
      context.handle(
        _clientReadingIdMeta,
        clientReadingId.isAcceptableOrUnknown(
          data['client_reading_id']!,
          _clientReadingIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_clientReadingIdMeta);
    }
    if (data.containsKey('meter_id')) {
      context.handle(
        _meterIdMeta,
        meterId.isAcceptableOrUnknown(data['meter_id']!, _meterIdMeta),
      );
    } else if (isInserting) {
      context.missing(_meterIdMeta);
    }
    if (data.containsKey('period_id')) {
      context.handle(
        _periodIdMeta,
        periodId.isAcceptableOrUnknown(data['period_id']!, _periodIdMeta),
      );
    } else if (isInserting) {
      context.missing(_periodIdMeta);
    }
    if (data.containsKey('inv_no')) {
      context.handle(
        _invNoMeta,
        invNo.isAcceptableOrUnknown(data['inv_no']!, _invNoMeta),
      );
    }
    if (data.containsKey('last_meter')) {
      context.handle(
        _lastMeterMeta,
        lastMeter.isAcceptableOrUnknown(data['last_meter']!, _lastMeterMeta),
      );
    } else if (isInserting) {
      context.missing(_lastMeterMeta);
    }
    if (data.containsKey('current_meter')) {
      context.handle(
        _currentMeterMeta,
        currentMeter.isAcceptableOrUnknown(
          data['current_meter']!,
          _currentMeterMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_currentMeterMeta);
    }
    if (data.containsKey('water_used')) {
      context.handle(
        _waterUsedMeta,
        waterUsed.isAcceptableOrUnknown(data['water_used']!, _waterUsedMeta),
      );
    } else if (isInserting) {
      context.missing(_waterUsedMeta);
    }
    if (data.containsKey('water_charge')) {
      context.handle(
        _waterChargeMeta,
        waterCharge.isAcceptableOrUnknown(
          data['water_charge']!,
          _waterChargeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_waterChargeMeta);
    }
    if (data.containsKey('reserve_fee')) {
      context.handle(
        _reserveFeeMeta,
        reserveFee.isAcceptableOrUnknown(data['reserve_fee']!, _reserveFeeMeta),
      );
    } else if (isInserting) {
      context.missing(_reserveFeeMeta);
    }
    if (data.containsKey('vat_amount')) {
      context.handle(
        _vatAmountMeta,
        vatAmount.isAcceptableOrUnknown(data['vat_amount']!, _vatAmountMeta),
      );
    } else if (isInserting) {
      context.missing(_vatAmountMeta);
    }
    if (data.containsKey('total_paid')) {
      context.handle(
        _totalPaidMeta,
        totalPaid.isAcceptableOrUnknown(data['total_paid']!, _totalPaidMeta),
      );
    } else if (isInserting) {
      context.missing(_totalPaidMeta);
    }
    if (data.containsKey('rate_version_hash')) {
      context.handle(
        _rateVersionHashMeta,
        rateVersionHash.isAcceptableOrUnknown(
          data['rate_version_hash']!,
          _rateVersionHashMeta,
        ),
      );
    }
    if (data.containsKey('photo_local_path')) {
      context.handle(
        _photoLocalPathMeta,
        photoLocalPath.isAcceptableOrUnknown(
          data['photo_local_path']!,
          _photoLocalPathMeta,
        ),
      );
    }
    if (data.containsKey('photo_remote_url')) {
      context.handle(
        _photoRemoteUrlMeta,
        photoRemoteUrl.isAcceptableOrUnknown(
          data['photo_remote_url']!,
          _photoRemoteUrlMeta,
        ),
      );
    }
    if (data.containsKey('photo_status')) {
      context.handle(
        _photoStatusMeta,
        photoStatus.isAcceptableOrUnknown(
          data['photo_status']!,
          _photoStatusMeta,
        ),
      );
    }
    if (data.containsKey('ocr_text')) {
      context.handle(
        _ocrTextMeta,
        ocrText.isAcceptableOrUnknown(data['ocr_text']!, _ocrTextMeta),
      );
    }
    if (data.containsKey('ocr_confidence')) {
      context.handle(
        _ocrConfidenceMeta,
        ocrConfidence.isAcceptableOrUnknown(
          data['ocr_confidence']!,
          _ocrConfidenceMeta,
        ),
      );
    }
    if (data.containsKey('recorded_at')) {
      context.handle(
        _recordedAtMeta,
        recordedAt.isAcceptableOrUnknown(data['recorded_at']!, _recordedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_recordedAtMeta);
    }
    if (data.containsKey('recorded_by')) {
      context.handle(
        _recordedByMeta,
        recordedBy.isAcceptableOrUnknown(data['recorded_by']!, _recordedByMeta),
      );
    }
    if (data.containsKey('sync_status')) {
      context.handle(
        _syncStatusMeta,
        syncStatus.isAcceptableOrUnknown(data['sync_status']!, _syncStatusMeta),
      );
    }
    if (data.containsKey('sync_attempts')) {
      context.handle(
        _syncAttemptsMeta,
        syncAttempts.isAcceptableOrUnknown(
          data['sync_attempts']!,
          _syncAttemptsMeta,
        ),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    if (data.containsKey('server_invoice_id')) {
      context.handle(
        _serverInvoiceIdMeta,
        serverInvoiceId.isAcceptableOrUnknown(
          data['server_invoice_id']!,
          _serverInvoiceIdMeta,
        ),
      );
    }
    if (data.containsKey('server_total')) {
      context.handle(
        _serverTotalMeta,
        serverTotal.isAcceptableOrUnknown(
          data['server_total']!,
          _serverTotalMeta,
        ),
      );
    }
    if (data.containsKey('printed_count')) {
      context.handle(
        _printedCountMeta,
        printedCount.isAcceptableOrUnknown(
          data['printed_count']!,
          _printedCountMeta,
        ),
      );
    }
    if (data.containsKey('last_printed_at')) {
      context.handle(
        _lastPrintedAtMeta,
        lastPrintedAt.isAcceptableOrUnknown(
          data['last_printed_at']!,
          _lastPrintedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {clientReadingId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {meterId, periodId},
  ];
  @override
  Reading map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Reading(
      clientReadingId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}client_reading_id'],
      )!,
      meterId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}meter_id'],
      )!,
      periodId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}period_id'],
      )!,
      invNo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}inv_no'],
      )!,
      lastMeter: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}last_meter'],
      )!,
      currentMeter: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}current_meter'],
      )!,
      waterUsed: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}water_used'],
      )!,
      waterCharge: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}water_charge'],
      )!,
      reserveFee: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}reserve_fee'],
      )!,
      vatAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}vat_amount'],
      )!,
      totalPaid: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}total_paid'],
      )!,
      rateVersionHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rate_version_hash'],
      )!,
      photoLocalPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_local_path'],
      ),
      photoRemoteUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_remote_url'],
      ),
      photoStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_status'],
      )!,
      ocrText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ocr_text'],
      ),
      ocrConfidence: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}ocr_confidence'],
      ),
      recordedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}recorded_at'],
      )!,
      recordedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recorded_by'],
      )!,
      syncStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_status'],
      )!,
      syncAttempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_attempts'],
      )!,
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
      serverInvoiceId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_invoice_id'],
      ),
      serverTotal: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}server_total'],
      ),
      printedCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}printed_count'],
      )!,
      lastPrintedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_printed_at'],
      ),
    );
  }

  @override
  $ReadingsTable createAlias(String alias) {
    return $ReadingsTable(attachedDatabase, alias);
  }
}

class Reading extends DataClass implements Insertable<Reading> {
  final String clientReadingId;
  final int meterId;
  final int periodId;
  final String invNo;
  final double lastMeter;
  final double currentMeter;
  final double waterUsed;
  final double waterCharge;
  final double reserveFee;
  final double vatAmount;
  final double totalPaid;
  final String rateVersionHash;
  final String? photoLocalPath;
  final String? photoRemoteUrl;
  final String photoStatus;
  final String? ocrText;
  final double? ocrConfidence;
  final DateTime recordedAt;
  final String recordedBy;
  final String syncStatus;
  final int syncAttempts;
  final String? lastError;
  final int? serverInvoiceId;
  final double? serverTotal;
  final int printedCount;
  final DateTime? lastPrintedAt;
  const Reading({
    required this.clientReadingId,
    required this.meterId,
    required this.periodId,
    required this.invNo,
    required this.lastMeter,
    required this.currentMeter,
    required this.waterUsed,
    required this.waterCharge,
    required this.reserveFee,
    required this.vatAmount,
    required this.totalPaid,
    required this.rateVersionHash,
    this.photoLocalPath,
    this.photoRemoteUrl,
    required this.photoStatus,
    this.ocrText,
    this.ocrConfidence,
    required this.recordedAt,
    required this.recordedBy,
    required this.syncStatus,
    required this.syncAttempts,
    this.lastError,
    this.serverInvoiceId,
    this.serverTotal,
    required this.printedCount,
    this.lastPrintedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['client_reading_id'] = Variable<String>(clientReadingId);
    map['meter_id'] = Variable<int>(meterId);
    map['period_id'] = Variable<int>(periodId);
    map['inv_no'] = Variable<String>(invNo);
    map['last_meter'] = Variable<double>(lastMeter);
    map['current_meter'] = Variable<double>(currentMeter);
    map['water_used'] = Variable<double>(waterUsed);
    map['water_charge'] = Variable<double>(waterCharge);
    map['reserve_fee'] = Variable<double>(reserveFee);
    map['vat_amount'] = Variable<double>(vatAmount);
    map['total_paid'] = Variable<double>(totalPaid);
    map['rate_version_hash'] = Variable<String>(rateVersionHash);
    if (!nullToAbsent || photoLocalPath != null) {
      map['photo_local_path'] = Variable<String>(photoLocalPath);
    }
    if (!nullToAbsent || photoRemoteUrl != null) {
      map['photo_remote_url'] = Variable<String>(photoRemoteUrl);
    }
    map['photo_status'] = Variable<String>(photoStatus);
    if (!nullToAbsent || ocrText != null) {
      map['ocr_text'] = Variable<String>(ocrText);
    }
    if (!nullToAbsent || ocrConfidence != null) {
      map['ocr_confidence'] = Variable<double>(ocrConfidence);
    }
    map['recorded_at'] = Variable<DateTime>(recordedAt);
    map['recorded_by'] = Variable<String>(recordedBy);
    map['sync_status'] = Variable<String>(syncStatus);
    map['sync_attempts'] = Variable<int>(syncAttempts);
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    if (!nullToAbsent || serverInvoiceId != null) {
      map['server_invoice_id'] = Variable<int>(serverInvoiceId);
    }
    if (!nullToAbsent || serverTotal != null) {
      map['server_total'] = Variable<double>(serverTotal);
    }
    map['printed_count'] = Variable<int>(printedCount);
    if (!nullToAbsent || lastPrintedAt != null) {
      map['last_printed_at'] = Variable<DateTime>(lastPrintedAt);
    }
    return map;
  }

  ReadingsCompanion toCompanion(bool nullToAbsent) {
    return ReadingsCompanion(
      clientReadingId: Value(clientReadingId),
      meterId: Value(meterId),
      periodId: Value(periodId),
      invNo: Value(invNo),
      lastMeter: Value(lastMeter),
      currentMeter: Value(currentMeter),
      waterUsed: Value(waterUsed),
      waterCharge: Value(waterCharge),
      reserveFee: Value(reserveFee),
      vatAmount: Value(vatAmount),
      totalPaid: Value(totalPaid),
      rateVersionHash: Value(rateVersionHash),
      photoLocalPath: photoLocalPath == null && nullToAbsent
          ? const Value.absent()
          : Value(photoLocalPath),
      photoRemoteUrl: photoRemoteUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(photoRemoteUrl),
      photoStatus: Value(photoStatus),
      ocrText: ocrText == null && nullToAbsent
          ? const Value.absent()
          : Value(ocrText),
      ocrConfidence: ocrConfidence == null && nullToAbsent
          ? const Value.absent()
          : Value(ocrConfidence),
      recordedAt: Value(recordedAt),
      recordedBy: Value(recordedBy),
      syncStatus: Value(syncStatus),
      syncAttempts: Value(syncAttempts),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
      serverInvoiceId: serverInvoiceId == null && nullToAbsent
          ? const Value.absent()
          : Value(serverInvoiceId),
      serverTotal: serverTotal == null && nullToAbsent
          ? const Value.absent()
          : Value(serverTotal),
      printedCount: Value(printedCount),
      lastPrintedAt: lastPrintedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastPrintedAt),
    );
  }

  factory Reading.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Reading(
      clientReadingId: serializer.fromJson<String>(json['clientReadingId']),
      meterId: serializer.fromJson<int>(json['meterId']),
      periodId: serializer.fromJson<int>(json['periodId']),
      invNo: serializer.fromJson<String>(json['invNo']),
      lastMeter: serializer.fromJson<double>(json['lastMeter']),
      currentMeter: serializer.fromJson<double>(json['currentMeter']),
      waterUsed: serializer.fromJson<double>(json['waterUsed']),
      waterCharge: serializer.fromJson<double>(json['waterCharge']),
      reserveFee: serializer.fromJson<double>(json['reserveFee']),
      vatAmount: serializer.fromJson<double>(json['vatAmount']),
      totalPaid: serializer.fromJson<double>(json['totalPaid']),
      rateVersionHash: serializer.fromJson<String>(json['rateVersionHash']),
      photoLocalPath: serializer.fromJson<String?>(json['photoLocalPath']),
      photoRemoteUrl: serializer.fromJson<String?>(json['photoRemoteUrl']),
      photoStatus: serializer.fromJson<String>(json['photoStatus']),
      ocrText: serializer.fromJson<String?>(json['ocrText']),
      ocrConfidence: serializer.fromJson<double?>(json['ocrConfidence']),
      recordedAt: serializer.fromJson<DateTime>(json['recordedAt']),
      recordedBy: serializer.fromJson<String>(json['recordedBy']),
      syncStatus: serializer.fromJson<String>(json['syncStatus']),
      syncAttempts: serializer.fromJson<int>(json['syncAttempts']),
      lastError: serializer.fromJson<String?>(json['lastError']),
      serverInvoiceId: serializer.fromJson<int?>(json['serverInvoiceId']),
      serverTotal: serializer.fromJson<double?>(json['serverTotal']),
      printedCount: serializer.fromJson<int>(json['printedCount']),
      lastPrintedAt: serializer.fromJson<DateTime?>(json['lastPrintedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'clientReadingId': serializer.toJson<String>(clientReadingId),
      'meterId': serializer.toJson<int>(meterId),
      'periodId': serializer.toJson<int>(periodId),
      'invNo': serializer.toJson<String>(invNo),
      'lastMeter': serializer.toJson<double>(lastMeter),
      'currentMeter': serializer.toJson<double>(currentMeter),
      'waterUsed': serializer.toJson<double>(waterUsed),
      'waterCharge': serializer.toJson<double>(waterCharge),
      'reserveFee': serializer.toJson<double>(reserveFee),
      'vatAmount': serializer.toJson<double>(vatAmount),
      'totalPaid': serializer.toJson<double>(totalPaid),
      'rateVersionHash': serializer.toJson<String>(rateVersionHash),
      'photoLocalPath': serializer.toJson<String?>(photoLocalPath),
      'photoRemoteUrl': serializer.toJson<String?>(photoRemoteUrl),
      'photoStatus': serializer.toJson<String>(photoStatus),
      'ocrText': serializer.toJson<String?>(ocrText),
      'ocrConfidence': serializer.toJson<double?>(ocrConfidence),
      'recordedAt': serializer.toJson<DateTime>(recordedAt),
      'recordedBy': serializer.toJson<String>(recordedBy),
      'syncStatus': serializer.toJson<String>(syncStatus),
      'syncAttempts': serializer.toJson<int>(syncAttempts),
      'lastError': serializer.toJson<String?>(lastError),
      'serverInvoiceId': serializer.toJson<int?>(serverInvoiceId),
      'serverTotal': serializer.toJson<double?>(serverTotal),
      'printedCount': serializer.toJson<int>(printedCount),
      'lastPrintedAt': serializer.toJson<DateTime?>(lastPrintedAt),
    };
  }

  Reading copyWith({
    String? clientReadingId,
    int? meterId,
    int? periodId,
    String? invNo,
    double? lastMeter,
    double? currentMeter,
    double? waterUsed,
    double? waterCharge,
    double? reserveFee,
    double? vatAmount,
    double? totalPaid,
    String? rateVersionHash,
    Value<String?> photoLocalPath = const Value.absent(),
    Value<String?> photoRemoteUrl = const Value.absent(),
    String? photoStatus,
    Value<String?> ocrText = const Value.absent(),
    Value<double?> ocrConfidence = const Value.absent(),
    DateTime? recordedAt,
    String? recordedBy,
    String? syncStatus,
    int? syncAttempts,
    Value<String?> lastError = const Value.absent(),
    Value<int?> serverInvoiceId = const Value.absent(),
    Value<double?> serverTotal = const Value.absent(),
    int? printedCount,
    Value<DateTime?> lastPrintedAt = const Value.absent(),
  }) => Reading(
    clientReadingId: clientReadingId ?? this.clientReadingId,
    meterId: meterId ?? this.meterId,
    periodId: periodId ?? this.periodId,
    invNo: invNo ?? this.invNo,
    lastMeter: lastMeter ?? this.lastMeter,
    currentMeter: currentMeter ?? this.currentMeter,
    waterUsed: waterUsed ?? this.waterUsed,
    waterCharge: waterCharge ?? this.waterCharge,
    reserveFee: reserveFee ?? this.reserveFee,
    vatAmount: vatAmount ?? this.vatAmount,
    totalPaid: totalPaid ?? this.totalPaid,
    rateVersionHash: rateVersionHash ?? this.rateVersionHash,
    photoLocalPath: photoLocalPath.present
        ? photoLocalPath.value
        : this.photoLocalPath,
    photoRemoteUrl: photoRemoteUrl.present
        ? photoRemoteUrl.value
        : this.photoRemoteUrl,
    photoStatus: photoStatus ?? this.photoStatus,
    ocrText: ocrText.present ? ocrText.value : this.ocrText,
    ocrConfidence: ocrConfidence.present
        ? ocrConfidence.value
        : this.ocrConfidence,
    recordedAt: recordedAt ?? this.recordedAt,
    recordedBy: recordedBy ?? this.recordedBy,
    syncStatus: syncStatus ?? this.syncStatus,
    syncAttempts: syncAttempts ?? this.syncAttempts,
    lastError: lastError.present ? lastError.value : this.lastError,
    serverInvoiceId: serverInvoiceId.present
        ? serverInvoiceId.value
        : this.serverInvoiceId,
    serverTotal: serverTotal.present ? serverTotal.value : this.serverTotal,
    printedCount: printedCount ?? this.printedCount,
    lastPrintedAt: lastPrintedAt.present
        ? lastPrintedAt.value
        : this.lastPrintedAt,
  );
  Reading copyWithCompanion(ReadingsCompanion data) {
    return Reading(
      clientReadingId: data.clientReadingId.present
          ? data.clientReadingId.value
          : this.clientReadingId,
      meterId: data.meterId.present ? data.meterId.value : this.meterId,
      periodId: data.periodId.present ? data.periodId.value : this.periodId,
      invNo: data.invNo.present ? data.invNo.value : this.invNo,
      lastMeter: data.lastMeter.present ? data.lastMeter.value : this.lastMeter,
      currentMeter: data.currentMeter.present
          ? data.currentMeter.value
          : this.currentMeter,
      waterUsed: data.waterUsed.present ? data.waterUsed.value : this.waterUsed,
      waterCharge: data.waterCharge.present
          ? data.waterCharge.value
          : this.waterCharge,
      reserveFee: data.reserveFee.present
          ? data.reserveFee.value
          : this.reserveFee,
      vatAmount: data.vatAmount.present ? data.vatAmount.value : this.vatAmount,
      totalPaid: data.totalPaid.present ? data.totalPaid.value : this.totalPaid,
      rateVersionHash: data.rateVersionHash.present
          ? data.rateVersionHash.value
          : this.rateVersionHash,
      photoLocalPath: data.photoLocalPath.present
          ? data.photoLocalPath.value
          : this.photoLocalPath,
      photoRemoteUrl: data.photoRemoteUrl.present
          ? data.photoRemoteUrl.value
          : this.photoRemoteUrl,
      photoStatus: data.photoStatus.present
          ? data.photoStatus.value
          : this.photoStatus,
      ocrText: data.ocrText.present ? data.ocrText.value : this.ocrText,
      ocrConfidence: data.ocrConfidence.present
          ? data.ocrConfidence.value
          : this.ocrConfidence,
      recordedAt: data.recordedAt.present
          ? data.recordedAt.value
          : this.recordedAt,
      recordedBy: data.recordedBy.present
          ? data.recordedBy.value
          : this.recordedBy,
      syncStatus: data.syncStatus.present
          ? data.syncStatus.value
          : this.syncStatus,
      syncAttempts: data.syncAttempts.present
          ? data.syncAttempts.value
          : this.syncAttempts,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
      serverInvoiceId: data.serverInvoiceId.present
          ? data.serverInvoiceId.value
          : this.serverInvoiceId,
      serverTotal: data.serverTotal.present
          ? data.serverTotal.value
          : this.serverTotal,
      printedCount: data.printedCount.present
          ? data.printedCount.value
          : this.printedCount,
      lastPrintedAt: data.lastPrintedAt.present
          ? data.lastPrintedAt.value
          : this.lastPrintedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Reading(')
          ..write('clientReadingId: $clientReadingId, ')
          ..write('meterId: $meterId, ')
          ..write('periodId: $periodId, ')
          ..write('invNo: $invNo, ')
          ..write('lastMeter: $lastMeter, ')
          ..write('currentMeter: $currentMeter, ')
          ..write('waterUsed: $waterUsed, ')
          ..write('waterCharge: $waterCharge, ')
          ..write('reserveFee: $reserveFee, ')
          ..write('vatAmount: $vatAmount, ')
          ..write('totalPaid: $totalPaid, ')
          ..write('rateVersionHash: $rateVersionHash, ')
          ..write('photoLocalPath: $photoLocalPath, ')
          ..write('photoRemoteUrl: $photoRemoteUrl, ')
          ..write('photoStatus: $photoStatus, ')
          ..write('ocrText: $ocrText, ')
          ..write('ocrConfidence: $ocrConfidence, ')
          ..write('recordedAt: $recordedAt, ')
          ..write('recordedBy: $recordedBy, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('syncAttempts: $syncAttempts, ')
          ..write('lastError: $lastError, ')
          ..write('serverInvoiceId: $serverInvoiceId, ')
          ..write('serverTotal: $serverTotal, ')
          ..write('printedCount: $printedCount, ')
          ..write('lastPrintedAt: $lastPrintedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    clientReadingId,
    meterId,
    periodId,
    invNo,
    lastMeter,
    currentMeter,
    waterUsed,
    waterCharge,
    reserveFee,
    vatAmount,
    totalPaid,
    rateVersionHash,
    photoLocalPath,
    photoRemoteUrl,
    photoStatus,
    ocrText,
    ocrConfidence,
    recordedAt,
    recordedBy,
    syncStatus,
    syncAttempts,
    lastError,
    serverInvoiceId,
    serverTotal,
    printedCount,
    lastPrintedAt,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Reading &&
          other.clientReadingId == this.clientReadingId &&
          other.meterId == this.meterId &&
          other.periodId == this.periodId &&
          other.invNo == this.invNo &&
          other.lastMeter == this.lastMeter &&
          other.currentMeter == this.currentMeter &&
          other.waterUsed == this.waterUsed &&
          other.waterCharge == this.waterCharge &&
          other.reserveFee == this.reserveFee &&
          other.vatAmount == this.vatAmount &&
          other.totalPaid == this.totalPaid &&
          other.rateVersionHash == this.rateVersionHash &&
          other.photoLocalPath == this.photoLocalPath &&
          other.photoRemoteUrl == this.photoRemoteUrl &&
          other.photoStatus == this.photoStatus &&
          other.ocrText == this.ocrText &&
          other.ocrConfidence == this.ocrConfidence &&
          other.recordedAt == this.recordedAt &&
          other.recordedBy == this.recordedBy &&
          other.syncStatus == this.syncStatus &&
          other.syncAttempts == this.syncAttempts &&
          other.lastError == this.lastError &&
          other.serverInvoiceId == this.serverInvoiceId &&
          other.serverTotal == this.serverTotal &&
          other.printedCount == this.printedCount &&
          other.lastPrintedAt == this.lastPrintedAt);
}

class ReadingsCompanion extends UpdateCompanion<Reading> {
  final Value<String> clientReadingId;
  final Value<int> meterId;
  final Value<int> periodId;
  final Value<String> invNo;
  final Value<double> lastMeter;
  final Value<double> currentMeter;
  final Value<double> waterUsed;
  final Value<double> waterCharge;
  final Value<double> reserveFee;
  final Value<double> vatAmount;
  final Value<double> totalPaid;
  final Value<String> rateVersionHash;
  final Value<String?> photoLocalPath;
  final Value<String?> photoRemoteUrl;
  final Value<String> photoStatus;
  final Value<String?> ocrText;
  final Value<double?> ocrConfidence;
  final Value<DateTime> recordedAt;
  final Value<String> recordedBy;
  final Value<String> syncStatus;
  final Value<int> syncAttempts;
  final Value<String?> lastError;
  final Value<int?> serverInvoiceId;
  final Value<double?> serverTotal;
  final Value<int> printedCount;
  final Value<DateTime?> lastPrintedAt;
  final Value<int> rowid;
  const ReadingsCompanion({
    this.clientReadingId = const Value.absent(),
    this.meterId = const Value.absent(),
    this.periodId = const Value.absent(),
    this.invNo = const Value.absent(),
    this.lastMeter = const Value.absent(),
    this.currentMeter = const Value.absent(),
    this.waterUsed = const Value.absent(),
    this.waterCharge = const Value.absent(),
    this.reserveFee = const Value.absent(),
    this.vatAmount = const Value.absent(),
    this.totalPaid = const Value.absent(),
    this.rateVersionHash = const Value.absent(),
    this.photoLocalPath = const Value.absent(),
    this.photoRemoteUrl = const Value.absent(),
    this.photoStatus = const Value.absent(),
    this.ocrText = const Value.absent(),
    this.ocrConfidence = const Value.absent(),
    this.recordedAt = const Value.absent(),
    this.recordedBy = const Value.absent(),
    this.syncStatus = const Value.absent(),
    this.syncAttempts = const Value.absent(),
    this.lastError = const Value.absent(),
    this.serverInvoiceId = const Value.absent(),
    this.serverTotal = const Value.absent(),
    this.printedCount = const Value.absent(),
    this.lastPrintedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingsCompanion.insert({
    required String clientReadingId,
    required int meterId,
    required int periodId,
    this.invNo = const Value.absent(),
    required double lastMeter,
    required double currentMeter,
    required double waterUsed,
    required double waterCharge,
    required double reserveFee,
    required double vatAmount,
    required double totalPaid,
    this.rateVersionHash = const Value.absent(),
    this.photoLocalPath = const Value.absent(),
    this.photoRemoteUrl = const Value.absent(),
    this.photoStatus = const Value.absent(),
    this.ocrText = const Value.absent(),
    this.ocrConfidence = const Value.absent(),
    required DateTime recordedAt,
    this.recordedBy = const Value.absent(),
    this.syncStatus = const Value.absent(),
    this.syncAttempts = const Value.absent(),
    this.lastError = const Value.absent(),
    this.serverInvoiceId = const Value.absent(),
    this.serverTotal = const Value.absent(),
    this.printedCount = const Value.absent(),
    this.lastPrintedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : clientReadingId = Value(clientReadingId),
       meterId = Value(meterId),
       periodId = Value(periodId),
       lastMeter = Value(lastMeter),
       currentMeter = Value(currentMeter),
       waterUsed = Value(waterUsed),
       waterCharge = Value(waterCharge),
       reserveFee = Value(reserveFee),
       vatAmount = Value(vatAmount),
       totalPaid = Value(totalPaid),
       recordedAt = Value(recordedAt);
  static Insertable<Reading> custom({
    Expression<String>? clientReadingId,
    Expression<int>? meterId,
    Expression<int>? periodId,
    Expression<String>? invNo,
    Expression<double>? lastMeter,
    Expression<double>? currentMeter,
    Expression<double>? waterUsed,
    Expression<double>? waterCharge,
    Expression<double>? reserveFee,
    Expression<double>? vatAmount,
    Expression<double>? totalPaid,
    Expression<String>? rateVersionHash,
    Expression<String>? photoLocalPath,
    Expression<String>? photoRemoteUrl,
    Expression<String>? photoStatus,
    Expression<String>? ocrText,
    Expression<double>? ocrConfidence,
    Expression<DateTime>? recordedAt,
    Expression<String>? recordedBy,
    Expression<String>? syncStatus,
    Expression<int>? syncAttempts,
    Expression<String>? lastError,
    Expression<int>? serverInvoiceId,
    Expression<double>? serverTotal,
    Expression<int>? printedCount,
    Expression<DateTime>? lastPrintedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (clientReadingId != null) 'client_reading_id': clientReadingId,
      if (meterId != null) 'meter_id': meterId,
      if (periodId != null) 'period_id': periodId,
      if (invNo != null) 'inv_no': invNo,
      if (lastMeter != null) 'last_meter': lastMeter,
      if (currentMeter != null) 'current_meter': currentMeter,
      if (waterUsed != null) 'water_used': waterUsed,
      if (waterCharge != null) 'water_charge': waterCharge,
      if (reserveFee != null) 'reserve_fee': reserveFee,
      if (vatAmount != null) 'vat_amount': vatAmount,
      if (totalPaid != null) 'total_paid': totalPaid,
      if (rateVersionHash != null) 'rate_version_hash': rateVersionHash,
      if (photoLocalPath != null) 'photo_local_path': photoLocalPath,
      if (photoRemoteUrl != null) 'photo_remote_url': photoRemoteUrl,
      if (photoStatus != null) 'photo_status': photoStatus,
      if (ocrText != null) 'ocr_text': ocrText,
      if (ocrConfidence != null) 'ocr_confidence': ocrConfidence,
      if (recordedAt != null) 'recorded_at': recordedAt,
      if (recordedBy != null) 'recorded_by': recordedBy,
      if (syncStatus != null) 'sync_status': syncStatus,
      if (syncAttempts != null) 'sync_attempts': syncAttempts,
      if (lastError != null) 'last_error': lastError,
      if (serverInvoiceId != null) 'server_invoice_id': serverInvoiceId,
      if (serverTotal != null) 'server_total': serverTotal,
      if (printedCount != null) 'printed_count': printedCount,
      if (lastPrintedAt != null) 'last_printed_at': lastPrintedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingsCompanion copyWith({
    Value<String>? clientReadingId,
    Value<int>? meterId,
    Value<int>? periodId,
    Value<String>? invNo,
    Value<double>? lastMeter,
    Value<double>? currentMeter,
    Value<double>? waterUsed,
    Value<double>? waterCharge,
    Value<double>? reserveFee,
    Value<double>? vatAmount,
    Value<double>? totalPaid,
    Value<String>? rateVersionHash,
    Value<String?>? photoLocalPath,
    Value<String?>? photoRemoteUrl,
    Value<String>? photoStatus,
    Value<String?>? ocrText,
    Value<double?>? ocrConfidence,
    Value<DateTime>? recordedAt,
    Value<String>? recordedBy,
    Value<String>? syncStatus,
    Value<int>? syncAttempts,
    Value<String?>? lastError,
    Value<int?>? serverInvoiceId,
    Value<double?>? serverTotal,
    Value<int>? printedCount,
    Value<DateTime?>? lastPrintedAt,
    Value<int>? rowid,
  }) {
    return ReadingsCompanion(
      clientReadingId: clientReadingId ?? this.clientReadingId,
      meterId: meterId ?? this.meterId,
      periodId: periodId ?? this.periodId,
      invNo: invNo ?? this.invNo,
      lastMeter: lastMeter ?? this.lastMeter,
      currentMeter: currentMeter ?? this.currentMeter,
      waterUsed: waterUsed ?? this.waterUsed,
      waterCharge: waterCharge ?? this.waterCharge,
      reserveFee: reserveFee ?? this.reserveFee,
      vatAmount: vatAmount ?? this.vatAmount,
      totalPaid: totalPaid ?? this.totalPaid,
      rateVersionHash: rateVersionHash ?? this.rateVersionHash,
      photoLocalPath: photoLocalPath ?? this.photoLocalPath,
      photoRemoteUrl: photoRemoteUrl ?? this.photoRemoteUrl,
      photoStatus: photoStatus ?? this.photoStatus,
      ocrText: ocrText ?? this.ocrText,
      ocrConfidence: ocrConfidence ?? this.ocrConfidence,
      recordedAt: recordedAt ?? this.recordedAt,
      recordedBy: recordedBy ?? this.recordedBy,
      syncStatus: syncStatus ?? this.syncStatus,
      syncAttempts: syncAttempts ?? this.syncAttempts,
      lastError: lastError ?? this.lastError,
      serverInvoiceId: serverInvoiceId ?? this.serverInvoiceId,
      serverTotal: serverTotal ?? this.serverTotal,
      printedCount: printedCount ?? this.printedCount,
      lastPrintedAt: lastPrintedAt ?? this.lastPrintedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (clientReadingId.present) {
      map['client_reading_id'] = Variable<String>(clientReadingId.value);
    }
    if (meterId.present) {
      map['meter_id'] = Variable<int>(meterId.value);
    }
    if (periodId.present) {
      map['period_id'] = Variable<int>(periodId.value);
    }
    if (invNo.present) {
      map['inv_no'] = Variable<String>(invNo.value);
    }
    if (lastMeter.present) {
      map['last_meter'] = Variable<double>(lastMeter.value);
    }
    if (currentMeter.present) {
      map['current_meter'] = Variable<double>(currentMeter.value);
    }
    if (waterUsed.present) {
      map['water_used'] = Variable<double>(waterUsed.value);
    }
    if (waterCharge.present) {
      map['water_charge'] = Variable<double>(waterCharge.value);
    }
    if (reserveFee.present) {
      map['reserve_fee'] = Variable<double>(reserveFee.value);
    }
    if (vatAmount.present) {
      map['vat_amount'] = Variable<double>(vatAmount.value);
    }
    if (totalPaid.present) {
      map['total_paid'] = Variable<double>(totalPaid.value);
    }
    if (rateVersionHash.present) {
      map['rate_version_hash'] = Variable<String>(rateVersionHash.value);
    }
    if (photoLocalPath.present) {
      map['photo_local_path'] = Variable<String>(photoLocalPath.value);
    }
    if (photoRemoteUrl.present) {
      map['photo_remote_url'] = Variable<String>(photoRemoteUrl.value);
    }
    if (photoStatus.present) {
      map['photo_status'] = Variable<String>(photoStatus.value);
    }
    if (ocrText.present) {
      map['ocr_text'] = Variable<String>(ocrText.value);
    }
    if (ocrConfidence.present) {
      map['ocr_confidence'] = Variable<double>(ocrConfidence.value);
    }
    if (recordedAt.present) {
      map['recorded_at'] = Variable<DateTime>(recordedAt.value);
    }
    if (recordedBy.present) {
      map['recorded_by'] = Variable<String>(recordedBy.value);
    }
    if (syncStatus.present) {
      map['sync_status'] = Variable<String>(syncStatus.value);
    }
    if (syncAttempts.present) {
      map['sync_attempts'] = Variable<int>(syncAttempts.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (serverInvoiceId.present) {
      map['server_invoice_id'] = Variable<int>(serverInvoiceId.value);
    }
    if (serverTotal.present) {
      map['server_total'] = Variable<double>(serverTotal.value);
    }
    if (printedCount.present) {
      map['printed_count'] = Variable<int>(printedCount.value);
    }
    if (lastPrintedAt.present) {
      map['last_printed_at'] = Variable<DateTime>(lastPrintedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingsCompanion(')
          ..write('clientReadingId: $clientReadingId, ')
          ..write('meterId: $meterId, ')
          ..write('periodId: $periodId, ')
          ..write('invNo: $invNo, ')
          ..write('lastMeter: $lastMeter, ')
          ..write('currentMeter: $currentMeter, ')
          ..write('waterUsed: $waterUsed, ')
          ..write('waterCharge: $waterCharge, ')
          ..write('reserveFee: $reserveFee, ')
          ..write('vatAmount: $vatAmount, ')
          ..write('totalPaid: $totalPaid, ')
          ..write('rateVersionHash: $rateVersionHash, ')
          ..write('photoLocalPath: $photoLocalPath, ')
          ..write('photoRemoteUrl: $photoRemoteUrl, ')
          ..write('photoStatus: $photoStatus, ')
          ..write('ocrText: $ocrText, ')
          ..write('ocrConfidence: $ocrConfidence, ')
          ..write('recordedAt: $recordedAt, ')
          ..write('recordedBy: $recordedBy, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('syncAttempts: $syncAttempts, ')
          ..write('lastError: $lastError, ')
          ..write('serverInvoiceId: $serverInvoiceId, ')
          ..write('serverTotal: $serverTotal, ')
          ..write('printedCount: $printedCount, ')
          ..write('lastPrintedAt: $lastPrintedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PrintJobsTable extends PrintJobs
    with TableInfo<$PrintJobsTable, PrintJob> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PrintJobsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _readingIdMeta = const VerificationMeta(
    'readingId',
  );
  @override
  late final GeneratedColumn<String> readingId = GeneratedColumn<String>(
    'reading_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _receiptSnapshotJsonMeta =
      const VerificationMeta('receiptSnapshotJson');
  @override
  late final GeneratedColumn<String> receiptSnapshotJson =
      GeneratedColumn<String>(
        'receipt_snapshot_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('queued'),
  );
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    readingId,
    receiptSnapshotJson,
    status,
    attempts,
    lastError,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'print_jobs';
  @override
  VerificationContext validateIntegrity(
    Insertable<PrintJob> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('reading_id')) {
      context.handle(
        _readingIdMeta,
        readingId.isAcceptableOrUnknown(data['reading_id']!, _readingIdMeta),
      );
    } else if (isInserting) {
      context.missing(_readingIdMeta);
    }
    if (data.containsKey('receipt_snapshot_json')) {
      context.handle(
        _receiptSnapshotJsonMeta,
        receiptSnapshotJson.isAcceptableOrUnknown(
          data['receipt_snapshot_json']!,
          _receiptSnapshotJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_receiptSnapshotJsonMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PrintJob map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PrintJob(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      readingId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reading_id'],
      )!,
      receiptSnapshotJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}receipt_snapshot_json'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $PrintJobsTable createAlias(String alias) {
    return $PrintJobsTable(attachedDatabase, alias);
  }
}

class PrintJob extends DataClass implements Insertable<PrintJob> {
  final String id;
  final String readingId;
  final String receiptSnapshotJson;
  final String status;
  final int attempts;
  final String? lastError;
  final DateTime createdAt;
  const PrintJob({
    required this.id,
    required this.readingId,
    required this.receiptSnapshotJson,
    required this.status,
    required this.attempts,
    this.lastError,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['reading_id'] = Variable<String>(readingId);
    map['receipt_snapshot_json'] = Variable<String>(receiptSnapshotJson);
    map['status'] = Variable<String>(status);
    map['attempts'] = Variable<int>(attempts);
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  PrintJobsCompanion toCompanion(bool nullToAbsent) {
    return PrintJobsCompanion(
      id: Value(id),
      readingId: Value(readingId),
      receiptSnapshotJson: Value(receiptSnapshotJson),
      status: Value(status),
      attempts: Value(attempts),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
      createdAt: Value(createdAt),
    );
  }

  factory PrintJob.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PrintJob(
      id: serializer.fromJson<String>(json['id']),
      readingId: serializer.fromJson<String>(json['readingId']),
      receiptSnapshotJson: serializer.fromJson<String>(
        json['receiptSnapshotJson'],
      ),
      status: serializer.fromJson<String>(json['status']),
      attempts: serializer.fromJson<int>(json['attempts']),
      lastError: serializer.fromJson<String?>(json['lastError']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'readingId': serializer.toJson<String>(readingId),
      'receiptSnapshotJson': serializer.toJson<String>(receiptSnapshotJson),
      'status': serializer.toJson<String>(status),
      'attempts': serializer.toJson<int>(attempts),
      'lastError': serializer.toJson<String?>(lastError),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  PrintJob copyWith({
    String? id,
    String? readingId,
    String? receiptSnapshotJson,
    String? status,
    int? attempts,
    Value<String?> lastError = const Value.absent(),
    DateTime? createdAt,
  }) => PrintJob(
    id: id ?? this.id,
    readingId: readingId ?? this.readingId,
    receiptSnapshotJson: receiptSnapshotJson ?? this.receiptSnapshotJson,
    status: status ?? this.status,
    attempts: attempts ?? this.attempts,
    lastError: lastError.present ? lastError.value : this.lastError,
    createdAt: createdAt ?? this.createdAt,
  );
  PrintJob copyWithCompanion(PrintJobsCompanion data) {
    return PrintJob(
      id: data.id.present ? data.id.value : this.id,
      readingId: data.readingId.present ? data.readingId.value : this.readingId,
      receiptSnapshotJson: data.receiptSnapshotJson.present
          ? data.receiptSnapshotJson.value
          : this.receiptSnapshotJson,
      status: data.status.present ? data.status.value : this.status,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PrintJob(')
          ..write('id: $id, ')
          ..write('readingId: $readingId, ')
          ..write('receiptSnapshotJson: $receiptSnapshotJson, ')
          ..write('status: $status, ')
          ..write('attempts: $attempts, ')
          ..write('lastError: $lastError, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    readingId,
    receiptSnapshotJson,
    status,
    attempts,
    lastError,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PrintJob &&
          other.id == this.id &&
          other.readingId == this.readingId &&
          other.receiptSnapshotJson == this.receiptSnapshotJson &&
          other.status == this.status &&
          other.attempts == this.attempts &&
          other.lastError == this.lastError &&
          other.createdAt == this.createdAt);
}

class PrintJobsCompanion extends UpdateCompanion<PrintJob> {
  final Value<String> id;
  final Value<String> readingId;
  final Value<String> receiptSnapshotJson;
  final Value<String> status;
  final Value<int> attempts;
  final Value<String?> lastError;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const PrintJobsCompanion({
    this.id = const Value.absent(),
    this.readingId = const Value.absent(),
    this.receiptSnapshotJson = const Value.absent(),
    this.status = const Value.absent(),
    this.attempts = const Value.absent(),
    this.lastError = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PrintJobsCompanion.insert({
    required String id,
    required String readingId,
    required String receiptSnapshotJson,
    this.status = const Value.absent(),
    this.attempts = const Value.absent(),
    this.lastError = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       readingId = Value(readingId),
       receiptSnapshotJson = Value(receiptSnapshotJson),
       createdAt = Value(createdAt);
  static Insertable<PrintJob> custom({
    Expression<String>? id,
    Expression<String>? readingId,
    Expression<String>? receiptSnapshotJson,
    Expression<String>? status,
    Expression<int>? attempts,
    Expression<String>? lastError,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (readingId != null) 'reading_id': readingId,
      if (receiptSnapshotJson != null)
        'receipt_snapshot_json': receiptSnapshotJson,
      if (status != null) 'status': status,
      if (attempts != null) 'attempts': attempts,
      if (lastError != null) 'last_error': lastError,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PrintJobsCompanion copyWith({
    Value<String>? id,
    Value<String>? readingId,
    Value<String>? receiptSnapshotJson,
    Value<String>? status,
    Value<int>? attempts,
    Value<String?>? lastError,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return PrintJobsCompanion(
      id: id ?? this.id,
      readingId: readingId ?? this.readingId,
      receiptSnapshotJson: receiptSnapshotJson ?? this.receiptSnapshotJson,
      status: status ?? this.status,
      attempts: attempts ?? this.attempts,
      lastError: lastError ?? this.lastError,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (readingId.present) {
      map['reading_id'] = Variable<String>(readingId.value);
    }
    if (receiptSnapshotJson.present) {
      map['receipt_snapshot_json'] = Variable<String>(
        receiptSnapshotJson.value,
      );
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PrintJobsCompanion(')
          ..write('id: $id, ')
          ..write('readingId: $readingId, ')
          ..write('receiptSnapshotJson: $receiptSnapshotJson, ')
          ..write('status: $status, ')
          ..write('attempts: $attempts, ')
          ..write('lastError: $lastError, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PrinterProfilesTable extends PrinterProfiles
    with TableInfo<$PrinterProfilesTable, PrinterProfile> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PrinterProfilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _deviceIdMeta = const VerificationMeta(
    'deviceId',
  );
  @override
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
    'device_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _transportMeta = const VerificationMeta(
    'transport',
  );
  @override
  late final GeneratedColumn<String> transport = GeneratedColumn<String>(
    'transport',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _paperMmMeta = const VerificationMeta(
    'paperMm',
  );
  @override
  late final GeneratedColumn<int> paperMm = GeneratedColumn<int>(
    'paper_mm',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(58),
  );
  static const VerificationMeta _rendererModeMeta = const VerificationMeta(
    'rendererMode',
  );
  @override
  late final GeneratedColumn<String> rendererMode = GeneratedColumn<String>(
    'renderer_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('auto'),
  );
  static const VerificationMeta _codepageMeta = const VerificationMeta(
    'codepage',
  );
  @override
  late final GeneratedColumn<String> codepage = GeneratedColumn<String>(
    'codepage',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bleMtuMeta = const VerificationMeta('bleMtu');
  @override
  late final GeneratedColumn<int> bleMtu = GeneratedColumn<int>(
    'ble_mtu',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _chunkDelayMsMeta = const VerificationMeta(
    'chunkDelayMs',
  );
  @override
  late final GeneratedColumn<int> chunkDelayMs = GeneratedColumn<int>(
    'chunk_delay_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastTestMsMeta = const VerificationMeta(
    'lastTestMs',
  );
  @override
  late final GeneratedColumn<int> lastTestMs = GeneratedColumn<int>(
    'last_test_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    deviceId,
    name,
    transport,
    paperMm,
    rendererMode,
    codepage,
    bleMtu,
    chunkDelayMs,
    lastTestMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'printer_profiles';
  @override
  VerificationContext validateIntegrity(
    Insertable<PrinterProfile> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('device_id')) {
      context.handle(
        _deviceIdMeta,
        deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deviceIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('transport')) {
      context.handle(
        _transportMeta,
        transport.isAcceptableOrUnknown(data['transport']!, _transportMeta),
      );
    } else if (isInserting) {
      context.missing(_transportMeta);
    }
    if (data.containsKey('paper_mm')) {
      context.handle(
        _paperMmMeta,
        paperMm.isAcceptableOrUnknown(data['paper_mm']!, _paperMmMeta),
      );
    }
    if (data.containsKey('renderer_mode')) {
      context.handle(
        _rendererModeMeta,
        rendererMode.isAcceptableOrUnknown(
          data['renderer_mode']!,
          _rendererModeMeta,
        ),
      );
    }
    if (data.containsKey('codepage')) {
      context.handle(
        _codepageMeta,
        codepage.isAcceptableOrUnknown(data['codepage']!, _codepageMeta),
      );
    }
    if (data.containsKey('ble_mtu')) {
      context.handle(
        _bleMtuMeta,
        bleMtu.isAcceptableOrUnknown(data['ble_mtu']!, _bleMtuMeta),
      );
    }
    if (data.containsKey('chunk_delay_ms')) {
      context.handle(
        _chunkDelayMsMeta,
        chunkDelayMs.isAcceptableOrUnknown(
          data['chunk_delay_ms']!,
          _chunkDelayMsMeta,
        ),
      );
    }
    if (data.containsKey('last_test_ms')) {
      context.handle(
        _lastTestMsMeta,
        lastTestMs.isAcceptableOrUnknown(
          data['last_test_ms']!,
          _lastTestMsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {deviceId};
  @override
  PrinterProfile map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PrinterProfile(
      deviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}device_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      transport: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}transport'],
      )!,
      paperMm: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paper_mm'],
      )!,
      rendererMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}renderer_mode'],
      )!,
      codepage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}codepage'],
      ),
      bleMtu: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ble_mtu'],
      ),
      chunkDelayMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chunk_delay_ms'],
      ),
      lastTestMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_test_ms'],
      ),
    );
  }

  @override
  $PrinterProfilesTable createAlias(String alias) {
    return $PrinterProfilesTable(attachedDatabase, alias);
  }
}

class PrinterProfile extends DataClass implements Insertable<PrinterProfile> {
  final String deviceId;
  final String name;
  final String transport;
  final int paperMm;
  final String rendererMode;
  final String? codepage;
  final int? bleMtu;
  final int? chunkDelayMs;
  final int? lastTestMs;
  const PrinterProfile({
    required this.deviceId,
    required this.name,
    required this.transport,
    required this.paperMm,
    required this.rendererMode,
    this.codepage,
    this.bleMtu,
    this.chunkDelayMs,
    this.lastTestMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['device_id'] = Variable<String>(deviceId);
    map['name'] = Variable<String>(name);
    map['transport'] = Variable<String>(transport);
    map['paper_mm'] = Variable<int>(paperMm);
    map['renderer_mode'] = Variable<String>(rendererMode);
    if (!nullToAbsent || codepage != null) {
      map['codepage'] = Variable<String>(codepage);
    }
    if (!nullToAbsent || bleMtu != null) {
      map['ble_mtu'] = Variable<int>(bleMtu);
    }
    if (!nullToAbsent || chunkDelayMs != null) {
      map['chunk_delay_ms'] = Variable<int>(chunkDelayMs);
    }
    if (!nullToAbsent || lastTestMs != null) {
      map['last_test_ms'] = Variable<int>(lastTestMs);
    }
    return map;
  }

  PrinterProfilesCompanion toCompanion(bool nullToAbsent) {
    return PrinterProfilesCompanion(
      deviceId: Value(deviceId),
      name: Value(name),
      transport: Value(transport),
      paperMm: Value(paperMm),
      rendererMode: Value(rendererMode),
      codepage: codepage == null && nullToAbsent
          ? const Value.absent()
          : Value(codepage),
      bleMtu: bleMtu == null && nullToAbsent
          ? const Value.absent()
          : Value(bleMtu),
      chunkDelayMs: chunkDelayMs == null && nullToAbsent
          ? const Value.absent()
          : Value(chunkDelayMs),
      lastTestMs: lastTestMs == null && nullToAbsent
          ? const Value.absent()
          : Value(lastTestMs),
    );
  }

  factory PrinterProfile.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PrinterProfile(
      deviceId: serializer.fromJson<String>(json['deviceId']),
      name: serializer.fromJson<String>(json['name']),
      transport: serializer.fromJson<String>(json['transport']),
      paperMm: serializer.fromJson<int>(json['paperMm']),
      rendererMode: serializer.fromJson<String>(json['rendererMode']),
      codepage: serializer.fromJson<String?>(json['codepage']),
      bleMtu: serializer.fromJson<int?>(json['bleMtu']),
      chunkDelayMs: serializer.fromJson<int?>(json['chunkDelayMs']),
      lastTestMs: serializer.fromJson<int?>(json['lastTestMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'deviceId': serializer.toJson<String>(deviceId),
      'name': serializer.toJson<String>(name),
      'transport': serializer.toJson<String>(transport),
      'paperMm': serializer.toJson<int>(paperMm),
      'rendererMode': serializer.toJson<String>(rendererMode),
      'codepage': serializer.toJson<String?>(codepage),
      'bleMtu': serializer.toJson<int?>(bleMtu),
      'chunkDelayMs': serializer.toJson<int?>(chunkDelayMs),
      'lastTestMs': serializer.toJson<int?>(lastTestMs),
    };
  }

  PrinterProfile copyWith({
    String? deviceId,
    String? name,
    String? transport,
    int? paperMm,
    String? rendererMode,
    Value<String?> codepage = const Value.absent(),
    Value<int?> bleMtu = const Value.absent(),
    Value<int?> chunkDelayMs = const Value.absent(),
    Value<int?> lastTestMs = const Value.absent(),
  }) => PrinterProfile(
    deviceId: deviceId ?? this.deviceId,
    name: name ?? this.name,
    transport: transport ?? this.transport,
    paperMm: paperMm ?? this.paperMm,
    rendererMode: rendererMode ?? this.rendererMode,
    codepage: codepage.present ? codepage.value : this.codepage,
    bleMtu: bleMtu.present ? bleMtu.value : this.bleMtu,
    chunkDelayMs: chunkDelayMs.present ? chunkDelayMs.value : this.chunkDelayMs,
    lastTestMs: lastTestMs.present ? lastTestMs.value : this.lastTestMs,
  );
  PrinterProfile copyWithCompanion(PrinterProfilesCompanion data) {
    return PrinterProfile(
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      name: data.name.present ? data.name.value : this.name,
      transport: data.transport.present ? data.transport.value : this.transport,
      paperMm: data.paperMm.present ? data.paperMm.value : this.paperMm,
      rendererMode: data.rendererMode.present
          ? data.rendererMode.value
          : this.rendererMode,
      codepage: data.codepage.present ? data.codepage.value : this.codepage,
      bleMtu: data.bleMtu.present ? data.bleMtu.value : this.bleMtu,
      chunkDelayMs: data.chunkDelayMs.present
          ? data.chunkDelayMs.value
          : this.chunkDelayMs,
      lastTestMs: data.lastTestMs.present
          ? data.lastTestMs.value
          : this.lastTestMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PrinterProfile(')
          ..write('deviceId: $deviceId, ')
          ..write('name: $name, ')
          ..write('transport: $transport, ')
          ..write('paperMm: $paperMm, ')
          ..write('rendererMode: $rendererMode, ')
          ..write('codepage: $codepage, ')
          ..write('bleMtu: $bleMtu, ')
          ..write('chunkDelayMs: $chunkDelayMs, ')
          ..write('lastTestMs: $lastTestMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    deviceId,
    name,
    transport,
    paperMm,
    rendererMode,
    codepage,
    bleMtu,
    chunkDelayMs,
    lastTestMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PrinterProfile &&
          other.deviceId == this.deviceId &&
          other.name == this.name &&
          other.transport == this.transport &&
          other.paperMm == this.paperMm &&
          other.rendererMode == this.rendererMode &&
          other.codepage == this.codepage &&
          other.bleMtu == this.bleMtu &&
          other.chunkDelayMs == this.chunkDelayMs &&
          other.lastTestMs == this.lastTestMs);
}

class PrinterProfilesCompanion extends UpdateCompanion<PrinterProfile> {
  final Value<String> deviceId;
  final Value<String> name;
  final Value<String> transport;
  final Value<int> paperMm;
  final Value<String> rendererMode;
  final Value<String?> codepage;
  final Value<int?> bleMtu;
  final Value<int?> chunkDelayMs;
  final Value<int?> lastTestMs;
  final Value<int> rowid;
  const PrinterProfilesCompanion({
    this.deviceId = const Value.absent(),
    this.name = const Value.absent(),
    this.transport = const Value.absent(),
    this.paperMm = const Value.absent(),
    this.rendererMode = const Value.absent(),
    this.codepage = const Value.absent(),
    this.bleMtu = const Value.absent(),
    this.chunkDelayMs = const Value.absent(),
    this.lastTestMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PrinterProfilesCompanion.insert({
    required String deviceId,
    required String name,
    required String transport,
    this.paperMm = const Value.absent(),
    this.rendererMode = const Value.absent(),
    this.codepage = const Value.absent(),
    this.bleMtu = const Value.absent(),
    this.chunkDelayMs = const Value.absent(),
    this.lastTestMs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : deviceId = Value(deviceId),
       name = Value(name),
       transport = Value(transport);
  static Insertable<PrinterProfile> custom({
    Expression<String>? deviceId,
    Expression<String>? name,
    Expression<String>? transport,
    Expression<int>? paperMm,
    Expression<String>? rendererMode,
    Expression<String>? codepage,
    Expression<int>? bleMtu,
    Expression<int>? chunkDelayMs,
    Expression<int>? lastTestMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (deviceId != null) 'device_id': deviceId,
      if (name != null) 'name': name,
      if (transport != null) 'transport': transport,
      if (paperMm != null) 'paper_mm': paperMm,
      if (rendererMode != null) 'renderer_mode': rendererMode,
      if (codepage != null) 'codepage': codepage,
      if (bleMtu != null) 'ble_mtu': bleMtu,
      if (chunkDelayMs != null) 'chunk_delay_ms': chunkDelayMs,
      if (lastTestMs != null) 'last_test_ms': lastTestMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PrinterProfilesCompanion copyWith({
    Value<String>? deviceId,
    Value<String>? name,
    Value<String>? transport,
    Value<int>? paperMm,
    Value<String>? rendererMode,
    Value<String?>? codepage,
    Value<int?>? bleMtu,
    Value<int?>? chunkDelayMs,
    Value<int?>? lastTestMs,
    Value<int>? rowid,
  }) {
    return PrinterProfilesCompanion(
      deviceId: deviceId ?? this.deviceId,
      name: name ?? this.name,
      transport: transport ?? this.transport,
      paperMm: paperMm ?? this.paperMm,
      rendererMode: rendererMode ?? this.rendererMode,
      codepage: codepage ?? this.codepage,
      bleMtu: bleMtu ?? this.bleMtu,
      chunkDelayMs: chunkDelayMs ?? this.chunkDelayMs,
      lastTestMs: lastTestMs ?? this.lastTestMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (transport.present) {
      map['transport'] = Variable<String>(transport.value);
    }
    if (paperMm.present) {
      map['paper_mm'] = Variable<int>(paperMm.value);
    }
    if (rendererMode.present) {
      map['renderer_mode'] = Variable<String>(rendererMode.value);
    }
    if (codepage.present) {
      map['codepage'] = Variable<String>(codepage.value);
    }
    if (bleMtu.present) {
      map['ble_mtu'] = Variable<int>(bleMtu.value);
    }
    if (chunkDelayMs.present) {
      map['chunk_delay_ms'] = Variable<int>(chunkDelayMs.value);
    }
    if (lastTestMs.present) {
      map['last_test_ms'] = Variable<int>(lastTestMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PrinterProfilesCompanion(')
          ..write('deviceId: $deviceId, ')
          ..write('name: $name, ')
          ..write('transport: $transport, ')
          ..write('paperMm: $paperMm, ')
          ..write('rendererMode: $rendererMode, ')
          ..write('codepage: $codepage, ')
          ..write('bleMtu: $bleMtu, ')
          ..write('chunkDelayMs: $chunkDelayMs, ')
          ..write('lastTestMs: $lastTestMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncStatesTable extends SyncStates
    with TableInfo<$SyncStatesTable, SyncState> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncState> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SyncState map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncState(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SyncStatesTable createAlias(String alias) {
    return $SyncStatesTable(attachedDatabase, alias);
  }
}

class SyncState extends DataClass implements Insertable<SyncState> {
  final String key;
  final String value;
  const SyncState({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SyncStatesCompanion toCompanion(bool nullToAbsent) {
    return SyncStatesCompanion(key: Value(key), value: Value(value));
  }

  factory SyncState.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncState(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  SyncState copyWith({String? key, String? value}) =>
      SyncState(key: key ?? this.key, value: value ?? this.value);
  SyncState copyWithCompanion(SyncStatesCompanion data) {
    return SyncState(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncState(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncState &&
          other.key == this.key &&
          other.value == this.value);
}

class SyncStatesCompanion extends UpdateCompanion<SyncState> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SyncStatesCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncStatesCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SyncState> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncStatesCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SyncStatesCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncStatesCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $OrgProfilesTable orgProfiles = $OrgProfilesTable(this);
  late final $PeriodsTable periods = $PeriodsTable(this);
  late final $RateConfigsTable rateConfigs = $RateConfigsTable(this);
  late final $RateTiersTable rateTiers = $RateTiersTable(this);
  late final $MeterRoutesTable meterRoutes = $MeterRoutesTable(this);
  late final $MetersTable meters = $MetersTable(this);
  late final $ReadingsTable readings = $ReadingsTable(this);
  late final $PrintJobsTable printJobs = $PrintJobsTable(this);
  late final $PrinterProfilesTable printerProfiles = $PrinterProfilesTable(
    this,
  );
  late final $SyncStatesTable syncStates = $SyncStatesTable(this);
  late final Index idxMetersRoute = Index(
    'idx_meters_route',
    'CREATE INDEX idx_meters_route ON meters (route_id)',
  );
  late final Index idxMetersZone = Index(
    'idx_meters_zone',
    'CREATE INDEX idx_meters_zone ON meters (zone_id)',
  );
  late final Index idxMetersSearch = Index(
    'idx_meters_search',
    'CREATE INDEX idx_meters_search ON meters (search_text)',
  );
  late final Index idxReadingsMeterPeriod = Index(
    'idx_readings_meter_period',
    'CREATE INDEX idx_readings_meter_period ON readings (meter_id, period_id)',
  );
  late final Index idxReadingsSyncStatus = Index(
    'idx_readings_sync_status',
    'CREATE INDEX idx_readings_sync_status ON readings (sync_status)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    orgProfiles,
    periods,
    rateConfigs,
    rateTiers,
    meterRoutes,
    meters,
    readings,
    printJobs,
    printerProfiles,
    syncStates,
    idxMetersRoute,
    idxMetersZone,
    idxMetersSearch,
    idxReadingsMeterPeriod,
    idxReadingsSyncStatus,
  ];
}

typedef $$OrgProfilesTableCreateCompanionBuilder =
    OrgProfilesCompanion Function({
      Value<int> orgId,
      Value<String> orgCode,
      required String orgName,
      Value<String> address,
      Value<String> phone,
      Value<double> vatPercent,
      Value<String> liffUrl,
      Value<String> meterPrefix,
    });
typedef $$OrgProfilesTableUpdateCompanionBuilder =
    OrgProfilesCompanion Function({
      Value<int> orgId,
      Value<String> orgCode,
      Value<String> orgName,
      Value<String> address,
      Value<String> phone,
      Value<double> vatPercent,
      Value<String> liffUrl,
      Value<String> meterPrefix,
    });

class $$OrgProfilesTableFilterComposer
    extends Composer<_$AppDatabase, $OrgProfilesTable> {
  $$OrgProfilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get orgId => $composableBuilder(
    column: $table.orgId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get orgCode => $composableBuilder(
    column: $table.orgCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get orgName => $composableBuilder(
    column: $table.orgName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get vatPercent => $composableBuilder(
    column: $table.vatPercent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get liffUrl => $composableBuilder(
    column: $table.liffUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get meterPrefix => $composableBuilder(
    column: $table.meterPrefix,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OrgProfilesTableOrderingComposer
    extends Composer<_$AppDatabase, $OrgProfilesTable> {
  $$OrgProfilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get orgId => $composableBuilder(
    column: $table.orgId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get orgCode => $composableBuilder(
    column: $table.orgCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get orgName => $composableBuilder(
    column: $table.orgName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get vatPercent => $composableBuilder(
    column: $table.vatPercent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get liffUrl => $composableBuilder(
    column: $table.liffUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get meterPrefix => $composableBuilder(
    column: $table.meterPrefix,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OrgProfilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $OrgProfilesTable> {
  $$OrgProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get orgId =>
      $composableBuilder(column: $table.orgId, builder: (column) => column);

  GeneratedColumn<String> get orgCode =>
      $composableBuilder(column: $table.orgCode, builder: (column) => column);

  GeneratedColumn<String> get orgName =>
      $composableBuilder(column: $table.orgName, builder: (column) => column);

  GeneratedColumn<String> get address =>
      $composableBuilder(column: $table.address, builder: (column) => column);

  GeneratedColumn<String> get phone =>
      $composableBuilder(column: $table.phone, builder: (column) => column);

  GeneratedColumn<double> get vatPercent => $composableBuilder(
    column: $table.vatPercent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get liffUrl =>
      $composableBuilder(column: $table.liffUrl, builder: (column) => column);

  GeneratedColumn<String> get meterPrefix => $composableBuilder(
    column: $table.meterPrefix,
    builder: (column) => column,
  );
}

class $$OrgProfilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $OrgProfilesTable,
          OrgProfile,
          $$OrgProfilesTableFilterComposer,
          $$OrgProfilesTableOrderingComposer,
          $$OrgProfilesTableAnnotationComposer,
          $$OrgProfilesTableCreateCompanionBuilder,
          $$OrgProfilesTableUpdateCompanionBuilder,
          (
            OrgProfile,
            BaseReferences<_$AppDatabase, $OrgProfilesTable, OrgProfile>,
          ),
          OrgProfile,
          PrefetchHooks Function()
        > {
  $$OrgProfilesTableTableManager(_$AppDatabase db, $OrgProfilesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OrgProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OrgProfilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OrgProfilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> orgId = const Value.absent(),
                Value<String> orgCode = const Value.absent(),
                Value<String> orgName = const Value.absent(),
                Value<String> address = const Value.absent(),
                Value<String> phone = const Value.absent(),
                Value<double> vatPercent = const Value.absent(),
                Value<String> liffUrl = const Value.absent(),
                Value<String> meterPrefix = const Value.absent(),
              }) => OrgProfilesCompanion(
                orgId: orgId,
                orgCode: orgCode,
                orgName: orgName,
                address: address,
                phone: phone,
                vatPercent: vatPercent,
                liffUrl: liffUrl,
                meterPrefix: meterPrefix,
              ),
          createCompanionCallback:
              ({
                Value<int> orgId = const Value.absent(),
                Value<String> orgCode = const Value.absent(),
                required String orgName,
                Value<String> address = const Value.absent(),
                Value<String> phone = const Value.absent(),
                Value<double> vatPercent = const Value.absent(),
                Value<String> liffUrl = const Value.absent(),
                Value<String> meterPrefix = const Value.absent(),
              }) => OrgProfilesCompanion.insert(
                orgId: orgId,
                orgCode: orgCode,
                orgName: orgName,
                address: address,
                phone: phone,
                vatPercent: vatPercent,
                liffUrl: liffUrl,
                meterPrefix: meterPrefix,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OrgProfilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $OrgProfilesTable,
      OrgProfile,
      $$OrgProfilesTableFilterComposer,
      $$OrgProfilesTableOrderingComposer,
      $$OrgProfilesTableAnnotationComposer,
      $$OrgProfilesTableCreateCompanionBuilder,
      $$OrgProfilesTableUpdateCompanionBuilder,
      (
        OrgProfile,
        BaseReferences<_$AppDatabase, $OrgProfilesTable, OrgProfile>,
      ),
      OrgProfile,
      PrefetchHooks Function()
    >;
typedef $$PeriodsTableCreateCompanionBuilder =
    PeriodsCompanion Function({
      Value<int> id,
      Value<int> orgId,
      required String periodName,
      required String startDate,
      required String endDate,
      required String status,
    });
typedef $$PeriodsTableUpdateCompanionBuilder =
    PeriodsCompanion Function({
      Value<int> id,
      Value<int> orgId,
      Value<String> periodName,
      Value<String> startDate,
      Value<String> endDate,
      Value<String> status,
    });

class $$PeriodsTableFilterComposer
    extends Composer<_$AppDatabase, $PeriodsTable> {
  $$PeriodsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get orgId => $composableBuilder(
    column: $table.orgId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get periodName => $composableBuilder(
    column: $table.periodName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PeriodsTableOrderingComposer
    extends Composer<_$AppDatabase, $PeriodsTable> {
  $$PeriodsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get orgId => $composableBuilder(
    column: $table.orgId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get periodName => $composableBuilder(
    column: $table.periodName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PeriodsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PeriodsTable> {
  $$PeriodsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get orgId =>
      $composableBuilder(column: $table.orgId, builder: (column) => column);

  GeneratedColumn<String> get periodName => $composableBuilder(
    column: $table.periodName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get startDate =>
      $composableBuilder(column: $table.startDate, builder: (column) => column);

  GeneratedColumn<String> get endDate =>
      $composableBuilder(column: $table.endDate, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);
}

class $$PeriodsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PeriodsTable,
          Period,
          $$PeriodsTableFilterComposer,
          $$PeriodsTableOrderingComposer,
          $$PeriodsTableAnnotationComposer,
          $$PeriodsTableCreateCompanionBuilder,
          $$PeriodsTableUpdateCompanionBuilder,
          (Period, BaseReferences<_$AppDatabase, $PeriodsTable, Period>),
          Period,
          PrefetchHooks Function()
        > {
  $$PeriodsTableTableManager(_$AppDatabase db, $PeriodsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PeriodsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PeriodsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PeriodsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> orgId = const Value.absent(),
                Value<String> periodName = const Value.absent(),
                Value<String> startDate = const Value.absent(),
                Value<String> endDate = const Value.absent(),
                Value<String> status = const Value.absent(),
              }) => PeriodsCompanion(
                id: id,
                orgId: orgId,
                periodName: periodName,
                startDate: startDate,
                endDate: endDate,
                status: status,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> orgId = const Value.absent(),
                required String periodName,
                required String startDate,
                required String endDate,
                required String status,
              }) => PeriodsCompanion.insert(
                id: id,
                orgId: orgId,
                periodName: periodName,
                startDate: startDate,
                endDate: endDate,
                status: status,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PeriodsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PeriodsTable,
      Period,
      $$PeriodsTableFilterComposer,
      $$PeriodsTableOrderingComposer,
      $$PeriodsTableAnnotationComposer,
      $$PeriodsTableCreateCompanionBuilder,
      $$PeriodsTableUpdateCompanionBuilder,
      (Period, BaseReferences<_$AppDatabase, $PeriodsTable, Period>),
      Period,
      PrefetchHooks Function()
    >;
typedef $$RateConfigsTableCreateCompanionBuilder =
    RateConfigsCompanion Function({
      Value<int> id,
      required int meterTypeId,
      Value<String> meterTypeName,
      required double reserveFee,
      required double vatPercent,
      required String versionHash,
    });
typedef $$RateConfigsTableUpdateCompanionBuilder =
    RateConfigsCompanion Function({
      Value<int> id,
      Value<int> meterTypeId,
      Value<String> meterTypeName,
      Value<double> reserveFee,
      Value<double> vatPercent,
      Value<String> versionHash,
    });

class $$RateConfigsTableFilterComposer
    extends Composer<_$AppDatabase, $RateConfigsTable> {
  $$RateConfigsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get meterTypeId => $composableBuilder(
    column: $table.meterTypeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get meterTypeName => $composableBuilder(
    column: $table.meterTypeName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get reserveFee => $composableBuilder(
    column: $table.reserveFee,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get vatPercent => $composableBuilder(
    column: $table.vatPercent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get versionHash => $composableBuilder(
    column: $table.versionHash,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RateConfigsTableOrderingComposer
    extends Composer<_$AppDatabase, $RateConfigsTable> {
  $$RateConfigsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get meterTypeId => $composableBuilder(
    column: $table.meterTypeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get meterTypeName => $composableBuilder(
    column: $table.meterTypeName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get reserveFee => $composableBuilder(
    column: $table.reserveFee,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get vatPercent => $composableBuilder(
    column: $table.vatPercent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get versionHash => $composableBuilder(
    column: $table.versionHash,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RateConfigsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RateConfigsTable> {
  $$RateConfigsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get meterTypeId => $composableBuilder(
    column: $table.meterTypeId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get meterTypeName => $composableBuilder(
    column: $table.meterTypeName,
    builder: (column) => column,
  );

  GeneratedColumn<double> get reserveFee => $composableBuilder(
    column: $table.reserveFee,
    builder: (column) => column,
  );

  GeneratedColumn<double> get vatPercent => $composableBuilder(
    column: $table.vatPercent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get versionHash => $composableBuilder(
    column: $table.versionHash,
    builder: (column) => column,
  );
}

class $$RateConfigsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RateConfigsTable,
          RateConfig,
          $$RateConfigsTableFilterComposer,
          $$RateConfigsTableOrderingComposer,
          $$RateConfigsTableAnnotationComposer,
          $$RateConfigsTableCreateCompanionBuilder,
          $$RateConfigsTableUpdateCompanionBuilder,
          (
            RateConfig,
            BaseReferences<_$AppDatabase, $RateConfigsTable, RateConfig>,
          ),
          RateConfig,
          PrefetchHooks Function()
        > {
  $$RateConfigsTableTableManager(_$AppDatabase db, $RateConfigsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RateConfigsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RateConfigsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RateConfigsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> meterTypeId = const Value.absent(),
                Value<String> meterTypeName = const Value.absent(),
                Value<double> reserveFee = const Value.absent(),
                Value<double> vatPercent = const Value.absent(),
                Value<String> versionHash = const Value.absent(),
              }) => RateConfigsCompanion(
                id: id,
                meterTypeId: meterTypeId,
                meterTypeName: meterTypeName,
                reserveFee: reserveFee,
                vatPercent: vatPercent,
                versionHash: versionHash,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int meterTypeId,
                Value<String> meterTypeName = const Value.absent(),
                required double reserveFee,
                required double vatPercent,
                required String versionHash,
              }) => RateConfigsCompanion.insert(
                id: id,
                meterTypeId: meterTypeId,
                meterTypeName: meterTypeName,
                reserveFee: reserveFee,
                vatPercent: vatPercent,
                versionHash: versionHash,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RateConfigsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RateConfigsTable,
      RateConfig,
      $$RateConfigsTableFilterComposer,
      $$RateConfigsTableOrderingComposer,
      $$RateConfigsTableAnnotationComposer,
      $$RateConfigsTableCreateCompanionBuilder,
      $$RateConfigsTableUpdateCompanionBuilder,
      (
        RateConfig,
        BaseReferences<_$AppDatabase, $RateConfigsTable, RateConfig>,
      ),
      RateConfig,
      PrefetchHooks Function()
    >;
typedef $$RateTiersTableCreateCompanionBuilder =
    RateTiersCompanion Function({
      required int rateConfigId,
      required int tierOrder,
      required int minUnits,
      Value<int?> maxUnits,
      required double ratePerUnit,
      Value<int> rowid,
    });
typedef $$RateTiersTableUpdateCompanionBuilder =
    RateTiersCompanion Function({
      Value<int> rateConfigId,
      Value<int> tierOrder,
      Value<int> minUnits,
      Value<int?> maxUnits,
      Value<double> ratePerUnit,
      Value<int> rowid,
    });

class $$RateTiersTableFilterComposer
    extends Composer<_$AppDatabase, $RateTiersTable> {
  $$RateTiersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get rateConfigId => $composableBuilder(
    column: $table.rateConfigId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get tierOrder => $composableBuilder(
    column: $table.tierOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get minUnits => $composableBuilder(
    column: $table.minUnits,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get maxUnits => $composableBuilder(
    column: $table.maxUnits,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get ratePerUnit => $composableBuilder(
    column: $table.ratePerUnit,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RateTiersTableOrderingComposer
    extends Composer<_$AppDatabase, $RateTiersTable> {
  $$RateTiersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get rateConfigId => $composableBuilder(
    column: $table.rateConfigId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get tierOrder => $composableBuilder(
    column: $table.tierOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get minUnits => $composableBuilder(
    column: $table.minUnits,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get maxUnits => $composableBuilder(
    column: $table.maxUnits,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get ratePerUnit => $composableBuilder(
    column: $table.ratePerUnit,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RateTiersTableAnnotationComposer
    extends Composer<_$AppDatabase, $RateTiersTable> {
  $$RateTiersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get rateConfigId => $composableBuilder(
    column: $table.rateConfigId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get tierOrder =>
      $composableBuilder(column: $table.tierOrder, builder: (column) => column);

  GeneratedColumn<int> get minUnits =>
      $composableBuilder(column: $table.minUnits, builder: (column) => column);

  GeneratedColumn<int> get maxUnits =>
      $composableBuilder(column: $table.maxUnits, builder: (column) => column);

  GeneratedColumn<double> get ratePerUnit => $composableBuilder(
    column: $table.ratePerUnit,
    builder: (column) => column,
  );
}

class $$RateTiersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RateTiersTable,
          RateTier,
          $$RateTiersTableFilterComposer,
          $$RateTiersTableOrderingComposer,
          $$RateTiersTableAnnotationComposer,
          $$RateTiersTableCreateCompanionBuilder,
          $$RateTiersTableUpdateCompanionBuilder,
          (RateTier, BaseReferences<_$AppDatabase, $RateTiersTable, RateTier>),
          RateTier,
          PrefetchHooks Function()
        > {
  $$RateTiersTableTableManager(_$AppDatabase db, $RateTiersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RateTiersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RateTiersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RateTiersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> rateConfigId = const Value.absent(),
                Value<int> tierOrder = const Value.absent(),
                Value<int> minUnits = const Value.absent(),
                Value<int?> maxUnits = const Value.absent(),
                Value<double> ratePerUnit = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RateTiersCompanion(
                rateConfigId: rateConfigId,
                tierOrder: tierOrder,
                minUnits: minUnits,
                maxUnits: maxUnits,
                ratePerUnit: ratePerUnit,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int rateConfigId,
                required int tierOrder,
                required int minUnits,
                Value<int?> maxUnits = const Value.absent(),
                required double ratePerUnit,
                Value<int> rowid = const Value.absent(),
              }) => RateTiersCompanion.insert(
                rateConfigId: rateConfigId,
                tierOrder: tierOrder,
                minUnits: minUnits,
                maxUnits: maxUnits,
                ratePerUnit: ratePerUnit,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RateTiersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RateTiersTable,
      RateTier,
      $$RateTiersTableFilterComposer,
      $$RateTiersTableOrderingComposer,
      $$RateTiersTableAnnotationComposer,
      $$RateTiersTableCreateCompanionBuilder,
      $$RateTiersTableUpdateCompanionBuilder,
      (RateTier, BaseReferences<_$AppDatabase, $RateTiersTable, RateTier>),
      RateTier,
      PrefetchHooks Function()
    >;
typedef $$MeterRoutesTableCreateCompanionBuilder =
    MeterRoutesCompanion Function({
      Value<int> id,
      Value<int> orgId,
      required String name,
      Value<int?> staffId,
    });
typedef $$MeterRoutesTableUpdateCompanionBuilder =
    MeterRoutesCompanion Function({
      Value<int> id,
      Value<int> orgId,
      Value<String> name,
      Value<int?> staffId,
    });

class $$MeterRoutesTableFilterComposer
    extends Composer<_$AppDatabase, $MeterRoutesTable> {
  $$MeterRoutesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get orgId => $composableBuilder(
    column: $table.orgId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get staffId => $composableBuilder(
    column: $table.staffId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MeterRoutesTableOrderingComposer
    extends Composer<_$AppDatabase, $MeterRoutesTable> {
  $$MeterRoutesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get orgId => $composableBuilder(
    column: $table.orgId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get staffId => $composableBuilder(
    column: $table.staffId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MeterRoutesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MeterRoutesTable> {
  $$MeterRoutesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get orgId =>
      $composableBuilder(column: $table.orgId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get staffId =>
      $composableBuilder(column: $table.staffId, builder: (column) => column);
}

class $$MeterRoutesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MeterRoutesTable,
          MeterRoute,
          $$MeterRoutesTableFilterComposer,
          $$MeterRoutesTableOrderingComposer,
          $$MeterRoutesTableAnnotationComposer,
          $$MeterRoutesTableCreateCompanionBuilder,
          $$MeterRoutesTableUpdateCompanionBuilder,
          (
            MeterRoute,
            BaseReferences<_$AppDatabase, $MeterRoutesTable, MeterRoute>,
          ),
          MeterRoute,
          PrefetchHooks Function()
        > {
  $$MeterRoutesTableTableManager(_$AppDatabase db, $MeterRoutesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MeterRoutesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MeterRoutesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MeterRoutesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> orgId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int?> staffId = const Value.absent(),
              }) => MeterRoutesCompanion(
                id: id,
                orgId: orgId,
                name: name,
                staffId: staffId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> orgId = const Value.absent(),
                required String name,
                Value<int?> staffId = const Value.absent(),
              }) => MeterRoutesCompanion.insert(
                id: id,
                orgId: orgId,
                name: name,
                staffId: staffId,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MeterRoutesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MeterRoutesTable,
      MeterRoute,
      $$MeterRoutesTableFilterComposer,
      $$MeterRoutesTableOrderingComposer,
      $$MeterRoutesTableAnnotationComposer,
      $$MeterRoutesTableCreateCompanionBuilder,
      $$MeterRoutesTableUpdateCompanionBuilder,
      (
        MeterRoute,
        BaseReferences<_$AppDatabase, $MeterRoutesTable, MeterRoute>,
      ),
      MeterRoute,
      PrefetchHooks Function()
    >;
typedef $$MetersTableCreateCompanionBuilder =
    MetersCompanion Function({
      Value<int> meterId,
      Value<int> orgId,
      required String homeownerName,
      required String houseNo,
      required String meternumber,
      required int zoneId,
      required String zoneName,
      Value<String> subzoneName,
      Value<int?> routeId,
      required int metertypeId,
      required String status,
      Value<String> cutmeter,
      required double lastMeterRecording,
      Value<String> homeownerAvatarUrl,
      required String searchText,
    });
typedef $$MetersTableUpdateCompanionBuilder =
    MetersCompanion Function({
      Value<int> meterId,
      Value<int> orgId,
      Value<String> homeownerName,
      Value<String> houseNo,
      Value<String> meternumber,
      Value<int> zoneId,
      Value<String> zoneName,
      Value<String> subzoneName,
      Value<int?> routeId,
      Value<int> metertypeId,
      Value<String> status,
      Value<String> cutmeter,
      Value<double> lastMeterRecording,
      Value<String> homeownerAvatarUrl,
      Value<String> searchText,
    });

class $$MetersTableFilterComposer
    extends Composer<_$AppDatabase, $MetersTable> {
  $$MetersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get meterId => $composableBuilder(
    column: $table.meterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get orgId => $composableBuilder(
    column: $table.orgId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeownerName => $composableBuilder(
    column: $table.homeownerName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get houseNo => $composableBuilder(
    column: $table.houseNo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get meternumber => $composableBuilder(
    column: $table.meternumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get zoneId => $composableBuilder(
    column: $table.zoneId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get zoneName => $composableBuilder(
    column: $table.zoneName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subzoneName => $composableBuilder(
    column: $table.subzoneName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get routeId => $composableBuilder(
    column: $table.routeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get metertypeId => $composableBuilder(
    column: $table.metertypeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cutmeter => $composableBuilder(
    column: $table.cutmeter,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lastMeterRecording => $composableBuilder(
    column: $table.lastMeterRecording,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeownerAvatarUrl => $composableBuilder(
    column: $table.homeownerAvatarUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MetersTableOrderingComposer
    extends Composer<_$AppDatabase, $MetersTable> {
  $$MetersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get meterId => $composableBuilder(
    column: $table.meterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get orgId => $composableBuilder(
    column: $table.orgId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeownerName => $composableBuilder(
    column: $table.homeownerName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get houseNo => $composableBuilder(
    column: $table.houseNo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get meternumber => $composableBuilder(
    column: $table.meternumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get zoneId => $composableBuilder(
    column: $table.zoneId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get zoneName => $composableBuilder(
    column: $table.zoneName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subzoneName => $composableBuilder(
    column: $table.subzoneName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get routeId => $composableBuilder(
    column: $table.routeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get metertypeId => $composableBuilder(
    column: $table.metertypeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cutmeter => $composableBuilder(
    column: $table.cutmeter,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lastMeterRecording => $composableBuilder(
    column: $table.lastMeterRecording,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeownerAvatarUrl => $composableBuilder(
    column: $table.homeownerAvatarUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MetersTableAnnotationComposer
    extends Composer<_$AppDatabase, $MetersTable> {
  $$MetersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get meterId =>
      $composableBuilder(column: $table.meterId, builder: (column) => column);

  GeneratedColumn<int> get orgId =>
      $composableBuilder(column: $table.orgId, builder: (column) => column);

  GeneratedColumn<String> get homeownerName => $composableBuilder(
    column: $table.homeownerName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get houseNo =>
      $composableBuilder(column: $table.houseNo, builder: (column) => column);

  GeneratedColumn<String> get meternumber => $composableBuilder(
    column: $table.meternumber,
    builder: (column) => column,
  );

  GeneratedColumn<int> get zoneId =>
      $composableBuilder(column: $table.zoneId, builder: (column) => column);

  GeneratedColumn<String> get zoneName =>
      $composableBuilder(column: $table.zoneName, builder: (column) => column);

  GeneratedColumn<String> get subzoneName => $composableBuilder(
    column: $table.subzoneName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get routeId =>
      $composableBuilder(column: $table.routeId, builder: (column) => column);

  GeneratedColumn<int> get metertypeId => $composableBuilder(
    column: $table.metertypeId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get cutmeter =>
      $composableBuilder(column: $table.cutmeter, builder: (column) => column);

  GeneratedColumn<double> get lastMeterRecording => $composableBuilder(
    column: $table.lastMeterRecording,
    builder: (column) => column,
  );

  GeneratedColumn<String> get homeownerAvatarUrl => $composableBuilder(
    column: $table.homeownerAvatarUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => column,
  );
}

class $$MetersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MetersTable,
          Meter,
          $$MetersTableFilterComposer,
          $$MetersTableOrderingComposer,
          $$MetersTableAnnotationComposer,
          $$MetersTableCreateCompanionBuilder,
          $$MetersTableUpdateCompanionBuilder,
          (Meter, BaseReferences<_$AppDatabase, $MetersTable, Meter>),
          Meter,
          PrefetchHooks Function()
        > {
  $$MetersTableTableManager(_$AppDatabase db, $MetersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MetersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MetersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MetersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> meterId = const Value.absent(),
                Value<int> orgId = const Value.absent(),
                Value<String> homeownerName = const Value.absent(),
                Value<String> houseNo = const Value.absent(),
                Value<String> meternumber = const Value.absent(),
                Value<int> zoneId = const Value.absent(),
                Value<String> zoneName = const Value.absent(),
                Value<String> subzoneName = const Value.absent(),
                Value<int?> routeId = const Value.absent(),
                Value<int> metertypeId = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> cutmeter = const Value.absent(),
                Value<double> lastMeterRecording = const Value.absent(),
                Value<String> homeownerAvatarUrl = const Value.absent(),
                Value<String> searchText = const Value.absent(),
              }) => MetersCompanion(
                meterId: meterId,
                orgId: orgId,
                homeownerName: homeownerName,
                houseNo: houseNo,
                meternumber: meternumber,
                zoneId: zoneId,
                zoneName: zoneName,
                subzoneName: subzoneName,
                routeId: routeId,
                metertypeId: metertypeId,
                status: status,
                cutmeter: cutmeter,
                lastMeterRecording: lastMeterRecording,
                homeownerAvatarUrl: homeownerAvatarUrl,
                searchText: searchText,
              ),
          createCompanionCallback:
              ({
                Value<int> meterId = const Value.absent(),
                Value<int> orgId = const Value.absent(),
                required String homeownerName,
                required String houseNo,
                required String meternumber,
                required int zoneId,
                required String zoneName,
                Value<String> subzoneName = const Value.absent(),
                Value<int?> routeId = const Value.absent(),
                required int metertypeId,
                required String status,
                Value<String> cutmeter = const Value.absent(),
                required double lastMeterRecording,
                Value<String> homeownerAvatarUrl = const Value.absent(),
                required String searchText,
              }) => MetersCompanion.insert(
                meterId: meterId,
                orgId: orgId,
                homeownerName: homeownerName,
                houseNo: houseNo,
                meternumber: meternumber,
                zoneId: zoneId,
                zoneName: zoneName,
                subzoneName: subzoneName,
                routeId: routeId,
                metertypeId: metertypeId,
                status: status,
                cutmeter: cutmeter,
                lastMeterRecording: lastMeterRecording,
                homeownerAvatarUrl: homeownerAvatarUrl,
                searchText: searchText,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MetersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MetersTable,
      Meter,
      $$MetersTableFilterComposer,
      $$MetersTableOrderingComposer,
      $$MetersTableAnnotationComposer,
      $$MetersTableCreateCompanionBuilder,
      $$MetersTableUpdateCompanionBuilder,
      (Meter, BaseReferences<_$AppDatabase, $MetersTable, Meter>),
      Meter,
      PrefetchHooks Function()
    >;
typedef $$ReadingsTableCreateCompanionBuilder =
    ReadingsCompanion Function({
      required String clientReadingId,
      required int meterId,
      required int periodId,
      Value<String> invNo,
      required double lastMeter,
      required double currentMeter,
      required double waterUsed,
      required double waterCharge,
      required double reserveFee,
      required double vatAmount,
      required double totalPaid,
      Value<String> rateVersionHash,
      Value<String?> photoLocalPath,
      Value<String?> photoRemoteUrl,
      Value<String> photoStatus,
      Value<String?> ocrText,
      Value<double?> ocrConfidence,
      required DateTime recordedAt,
      Value<String> recordedBy,
      Value<String> syncStatus,
      Value<int> syncAttempts,
      Value<String?> lastError,
      Value<int?> serverInvoiceId,
      Value<double?> serverTotal,
      Value<int> printedCount,
      Value<DateTime?> lastPrintedAt,
      Value<int> rowid,
    });
typedef $$ReadingsTableUpdateCompanionBuilder =
    ReadingsCompanion Function({
      Value<String> clientReadingId,
      Value<int> meterId,
      Value<int> periodId,
      Value<String> invNo,
      Value<double> lastMeter,
      Value<double> currentMeter,
      Value<double> waterUsed,
      Value<double> waterCharge,
      Value<double> reserveFee,
      Value<double> vatAmount,
      Value<double> totalPaid,
      Value<String> rateVersionHash,
      Value<String?> photoLocalPath,
      Value<String?> photoRemoteUrl,
      Value<String> photoStatus,
      Value<String?> ocrText,
      Value<double?> ocrConfidence,
      Value<DateTime> recordedAt,
      Value<String> recordedBy,
      Value<String> syncStatus,
      Value<int> syncAttempts,
      Value<String?> lastError,
      Value<int?> serverInvoiceId,
      Value<double?> serverTotal,
      Value<int> printedCount,
      Value<DateTime?> lastPrintedAt,
      Value<int> rowid,
    });

class $$ReadingsTableFilterComposer
    extends Composer<_$AppDatabase, $ReadingsTable> {
  $$ReadingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get clientReadingId => $composableBuilder(
    column: $table.clientReadingId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get meterId => $composableBuilder(
    column: $table.meterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get periodId => $composableBuilder(
    column: $table.periodId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get invNo => $composableBuilder(
    column: $table.invNo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lastMeter => $composableBuilder(
    column: $table.lastMeter,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get currentMeter => $composableBuilder(
    column: $table.currentMeter,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get waterUsed => $composableBuilder(
    column: $table.waterUsed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get waterCharge => $composableBuilder(
    column: $table.waterCharge,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get reserveFee => $composableBuilder(
    column: $table.reserveFee,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get vatAmount => $composableBuilder(
    column: $table.vatAmount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get totalPaid => $composableBuilder(
    column: $table.totalPaid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rateVersionHash => $composableBuilder(
    column: $table.rateVersionHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoLocalPath => $composableBuilder(
    column: $table.photoLocalPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoRemoteUrl => $composableBuilder(
    column: $table.photoRemoteUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoStatus => $composableBuilder(
    column: $table.photoStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ocrText => $composableBuilder(
    column: $table.ocrText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get ocrConfidence => $composableBuilder(
    column: $table.ocrConfidence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordedBy => $composableBuilder(
    column: $table.recordedBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncAttempts => $composableBuilder(
    column: $table.syncAttempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverInvoiceId => $composableBuilder(
    column: $table.serverInvoiceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get serverTotal => $composableBuilder(
    column: $table.serverTotal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get printedCount => $composableBuilder(
    column: $table.printedCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastPrintedAt => $composableBuilder(
    column: $table.lastPrintedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReadingsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReadingsTable> {
  $$ReadingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get clientReadingId => $composableBuilder(
    column: $table.clientReadingId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get meterId => $composableBuilder(
    column: $table.meterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get periodId => $composableBuilder(
    column: $table.periodId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get invNo => $composableBuilder(
    column: $table.invNo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lastMeter => $composableBuilder(
    column: $table.lastMeter,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get currentMeter => $composableBuilder(
    column: $table.currentMeter,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get waterUsed => $composableBuilder(
    column: $table.waterUsed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get waterCharge => $composableBuilder(
    column: $table.waterCharge,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get reserveFee => $composableBuilder(
    column: $table.reserveFee,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get vatAmount => $composableBuilder(
    column: $table.vatAmount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get totalPaid => $composableBuilder(
    column: $table.totalPaid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rateVersionHash => $composableBuilder(
    column: $table.rateVersionHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoLocalPath => $composableBuilder(
    column: $table.photoLocalPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoRemoteUrl => $composableBuilder(
    column: $table.photoRemoteUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoStatus => $composableBuilder(
    column: $table.photoStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ocrText => $composableBuilder(
    column: $table.ocrText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get ocrConfidence => $composableBuilder(
    column: $table.ocrConfidence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordedBy => $composableBuilder(
    column: $table.recordedBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncAttempts => $composableBuilder(
    column: $table.syncAttempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverInvoiceId => $composableBuilder(
    column: $table.serverInvoiceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get serverTotal => $composableBuilder(
    column: $table.serverTotal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get printedCount => $composableBuilder(
    column: $table.printedCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastPrintedAt => $composableBuilder(
    column: $table.lastPrintedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReadingsTable> {
  $$ReadingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get clientReadingId => $composableBuilder(
    column: $table.clientReadingId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get meterId =>
      $composableBuilder(column: $table.meterId, builder: (column) => column);

  GeneratedColumn<int> get periodId =>
      $composableBuilder(column: $table.periodId, builder: (column) => column);

  GeneratedColumn<String> get invNo =>
      $composableBuilder(column: $table.invNo, builder: (column) => column);

  GeneratedColumn<double> get lastMeter =>
      $composableBuilder(column: $table.lastMeter, builder: (column) => column);

  GeneratedColumn<double> get currentMeter => $composableBuilder(
    column: $table.currentMeter,
    builder: (column) => column,
  );

  GeneratedColumn<double> get waterUsed =>
      $composableBuilder(column: $table.waterUsed, builder: (column) => column);

  GeneratedColumn<double> get waterCharge => $composableBuilder(
    column: $table.waterCharge,
    builder: (column) => column,
  );

  GeneratedColumn<double> get reserveFee => $composableBuilder(
    column: $table.reserveFee,
    builder: (column) => column,
  );

  GeneratedColumn<double> get vatAmount =>
      $composableBuilder(column: $table.vatAmount, builder: (column) => column);

  GeneratedColumn<double> get totalPaid =>
      $composableBuilder(column: $table.totalPaid, builder: (column) => column);

  GeneratedColumn<String> get rateVersionHash => $composableBuilder(
    column: $table.rateVersionHash,
    builder: (column) => column,
  );

  GeneratedColumn<String> get photoLocalPath => $composableBuilder(
    column: $table.photoLocalPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get photoRemoteUrl => $composableBuilder(
    column: $table.photoRemoteUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get photoStatus => $composableBuilder(
    column: $table.photoStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get ocrText =>
      $composableBuilder(column: $table.ocrText, builder: (column) => column);

  GeneratedColumn<double> get ocrConfidence => $composableBuilder(
    column: $table.ocrConfidence,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recordedBy => $composableBuilder(
    column: $table.recordedBy,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => column,
  );

  GeneratedColumn<int> get syncAttempts => $composableBuilder(
    column: $table.syncAttempts,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);

  GeneratedColumn<int> get serverInvoiceId => $composableBuilder(
    column: $table.serverInvoiceId,
    builder: (column) => column,
  );

  GeneratedColumn<double> get serverTotal => $composableBuilder(
    column: $table.serverTotal,
    builder: (column) => column,
  );

  GeneratedColumn<int> get printedCount => $composableBuilder(
    column: $table.printedCount,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastPrintedAt => $composableBuilder(
    column: $table.lastPrintedAt,
    builder: (column) => column,
  );
}

class $$ReadingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReadingsTable,
          Reading,
          $$ReadingsTableFilterComposer,
          $$ReadingsTableOrderingComposer,
          $$ReadingsTableAnnotationComposer,
          $$ReadingsTableCreateCompanionBuilder,
          $$ReadingsTableUpdateCompanionBuilder,
          (Reading, BaseReferences<_$AppDatabase, $ReadingsTable, Reading>),
          Reading,
          PrefetchHooks Function()
        > {
  $$ReadingsTableTableManager(_$AppDatabase db, $ReadingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReadingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> clientReadingId = const Value.absent(),
                Value<int> meterId = const Value.absent(),
                Value<int> periodId = const Value.absent(),
                Value<String> invNo = const Value.absent(),
                Value<double> lastMeter = const Value.absent(),
                Value<double> currentMeter = const Value.absent(),
                Value<double> waterUsed = const Value.absent(),
                Value<double> waterCharge = const Value.absent(),
                Value<double> reserveFee = const Value.absent(),
                Value<double> vatAmount = const Value.absent(),
                Value<double> totalPaid = const Value.absent(),
                Value<String> rateVersionHash = const Value.absent(),
                Value<String?> photoLocalPath = const Value.absent(),
                Value<String?> photoRemoteUrl = const Value.absent(),
                Value<String> photoStatus = const Value.absent(),
                Value<String?> ocrText = const Value.absent(),
                Value<double?> ocrConfidence = const Value.absent(),
                Value<DateTime> recordedAt = const Value.absent(),
                Value<String> recordedBy = const Value.absent(),
                Value<String> syncStatus = const Value.absent(),
                Value<int> syncAttempts = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int?> serverInvoiceId = const Value.absent(),
                Value<double?> serverTotal = const Value.absent(),
                Value<int> printedCount = const Value.absent(),
                Value<DateTime?> lastPrintedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingsCompanion(
                clientReadingId: clientReadingId,
                meterId: meterId,
                periodId: periodId,
                invNo: invNo,
                lastMeter: lastMeter,
                currentMeter: currentMeter,
                waterUsed: waterUsed,
                waterCharge: waterCharge,
                reserveFee: reserveFee,
                vatAmount: vatAmount,
                totalPaid: totalPaid,
                rateVersionHash: rateVersionHash,
                photoLocalPath: photoLocalPath,
                photoRemoteUrl: photoRemoteUrl,
                photoStatus: photoStatus,
                ocrText: ocrText,
                ocrConfidence: ocrConfidence,
                recordedAt: recordedAt,
                recordedBy: recordedBy,
                syncStatus: syncStatus,
                syncAttempts: syncAttempts,
                lastError: lastError,
                serverInvoiceId: serverInvoiceId,
                serverTotal: serverTotal,
                printedCount: printedCount,
                lastPrintedAt: lastPrintedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String clientReadingId,
                required int meterId,
                required int periodId,
                Value<String> invNo = const Value.absent(),
                required double lastMeter,
                required double currentMeter,
                required double waterUsed,
                required double waterCharge,
                required double reserveFee,
                required double vatAmount,
                required double totalPaid,
                Value<String> rateVersionHash = const Value.absent(),
                Value<String?> photoLocalPath = const Value.absent(),
                Value<String?> photoRemoteUrl = const Value.absent(),
                Value<String> photoStatus = const Value.absent(),
                Value<String?> ocrText = const Value.absent(),
                Value<double?> ocrConfidence = const Value.absent(),
                required DateTime recordedAt,
                Value<String> recordedBy = const Value.absent(),
                Value<String> syncStatus = const Value.absent(),
                Value<int> syncAttempts = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int?> serverInvoiceId = const Value.absent(),
                Value<double?> serverTotal = const Value.absent(),
                Value<int> printedCount = const Value.absent(),
                Value<DateTime?> lastPrintedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingsCompanion.insert(
                clientReadingId: clientReadingId,
                meterId: meterId,
                periodId: periodId,
                invNo: invNo,
                lastMeter: lastMeter,
                currentMeter: currentMeter,
                waterUsed: waterUsed,
                waterCharge: waterCharge,
                reserveFee: reserveFee,
                vatAmount: vatAmount,
                totalPaid: totalPaid,
                rateVersionHash: rateVersionHash,
                photoLocalPath: photoLocalPath,
                photoRemoteUrl: photoRemoteUrl,
                photoStatus: photoStatus,
                ocrText: ocrText,
                ocrConfidence: ocrConfidence,
                recordedAt: recordedAt,
                recordedBy: recordedBy,
                syncStatus: syncStatus,
                syncAttempts: syncAttempts,
                lastError: lastError,
                serverInvoiceId: serverInvoiceId,
                serverTotal: serverTotal,
                printedCount: printedCount,
                lastPrintedAt: lastPrintedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReadingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReadingsTable,
      Reading,
      $$ReadingsTableFilterComposer,
      $$ReadingsTableOrderingComposer,
      $$ReadingsTableAnnotationComposer,
      $$ReadingsTableCreateCompanionBuilder,
      $$ReadingsTableUpdateCompanionBuilder,
      (Reading, BaseReferences<_$AppDatabase, $ReadingsTable, Reading>),
      Reading,
      PrefetchHooks Function()
    >;
typedef $$PrintJobsTableCreateCompanionBuilder =
    PrintJobsCompanion Function({
      required String id,
      required String readingId,
      required String receiptSnapshotJson,
      Value<String> status,
      Value<int> attempts,
      Value<String?> lastError,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$PrintJobsTableUpdateCompanionBuilder =
    PrintJobsCompanion Function({
      Value<String> id,
      Value<String> readingId,
      Value<String> receiptSnapshotJson,
      Value<String> status,
      Value<int> attempts,
      Value<String?> lastError,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$PrintJobsTableFilterComposer
    extends Composer<_$AppDatabase, $PrintJobsTable> {
  $$PrintJobsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get readingId => $composableBuilder(
    column: $table.readingId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get receiptSnapshotJson => $composableBuilder(
    column: $table.receiptSnapshotJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PrintJobsTableOrderingComposer
    extends Composer<_$AppDatabase, $PrintJobsTable> {
  $$PrintJobsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get readingId => $composableBuilder(
    column: $table.readingId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get receiptSnapshotJson => $composableBuilder(
    column: $table.receiptSnapshotJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PrintJobsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PrintJobsTable> {
  $$PrintJobsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get readingId =>
      $composableBuilder(column: $table.readingId, builder: (column) => column);

  GeneratedColumn<String> get receiptSnapshotJson => $composableBuilder(
    column: $table.receiptSnapshotJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$PrintJobsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PrintJobsTable,
          PrintJob,
          $$PrintJobsTableFilterComposer,
          $$PrintJobsTableOrderingComposer,
          $$PrintJobsTableAnnotationComposer,
          $$PrintJobsTableCreateCompanionBuilder,
          $$PrintJobsTableUpdateCompanionBuilder,
          (PrintJob, BaseReferences<_$AppDatabase, $PrintJobsTable, PrintJob>),
          PrintJob,
          PrefetchHooks Function()
        > {
  $$PrintJobsTableTableManager(_$AppDatabase db, $PrintJobsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PrintJobsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PrintJobsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PrintJobsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> readingId = const Value.absent(),
                Value<String> receiptSnapshotJson = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PrintJobsCompanion(
                id: id,
                readingId: readingId,
                receiptSnapshotJson: receiptSnapshotJson,
                status: status,
                attempts: attempts,
                lastError: lastError,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String readingId,
                required String receiptSnapshotJson,
                Value<String> status = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => PrintJobsCompanion.insert(
                id: id,
                readingId: readingId,
                receiptSnapshotJson: receiptSnapshotJson,
                status: status,
                attempts: attempts,
                lastError: lastError,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PrintJobsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PrintJobsTable,
      PrintJob,
      $$PrintJobsTableFilterComposer,
      $$PrintJobsTableOrderingComposer,
      $$PrintJobsTableAnnotationComposer,
      $$PrintJobsTableCreateCompanionBuilder,
      $$PrintJobsTableUpdateCompanionBuilder,
      (PrintJob, BaseReferences<_$AppDatabase, $PrintJobsTable, PrintJob>),
      PrintJob,
      PrefetchHooks Function()
    >;
typedef $$PrinterProfilesTableCreateCompanionBuilder =
    PrinterProfilesCompanion Function({
      required String deviceId,
      required String name,
      required String transport,
      Value<int> paperMm,
      Value<String> rendererMode,
      Value<String?> codepage,
      Value<int?> bleMtu,
      Value<int?> chunkDelayMs,
      Value<int?> lastTestMs,
      Value<int> rowid,
    });
typedef $$PrinterProfilesTableUpdateCompanionBuilder =
    PrinterProfilesCompanion Function({
      Value<String> deviceId,
      Value<String> name,
      Value<String> transport,
      Value<int> paperMm,
      Value<String> rendererMode,
      Value<String?> codepage,
      Value<int?> bleMtu,
      Value<int?> chunkDelayMs,
      Value<int?> lastTestMs,
      Value<int> rowid,
    });

class $$PrinterProfilesTableFilterComposer
    extends Composer<_$AppDatabase, $PrinterProfilesTable> {
  $$PrinterProfilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get transport => $composableBuilder(
    column: $table.transport,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get paperMm => $composableBuilder(
    column: $table.paperMm,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rendererMode => $composableBuilder(
    column: $table.rendererMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get codepage => $composableBuilder(
    column: $table.codepage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get bleMtu => $composableBuilder(
    column: $table.bleMtu,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get chunkDelayMs => $composableBuilder(
    column: $table.chunkDelayMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastTestMs => $composableBuilder(
    column: $table.lastTestMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PrinterProfilesTableOrderingComposer
    extends Composer<_$AppDatabase, $PrinterProfilesTable> {
  $$PrinterProfilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get transport => $composableBuilder(
    column: $table.transport,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get paperMm => $composableBuilder(
    column: $table.paperMm,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rendererMode => $composableBuilder(
    column: $table.rendererMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get codepage => $composableBuilder(
    column: $table.codepage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get bleMtu => $composableBuilder(
    column: $table.bleMtu,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get chunkDelayMs => $composableBuilder(
    column: $table.chunkDelayMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastTestMs => $composableBuilder(
    column: $table.lastTestMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PrinterProfilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $PrinterProfilesTable> {
  $$PrinterProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get transport =>
      $composableBuilder(column: $table.transport, builder: (column) => column);

  GeneratedColumn<int> get paperMm =>
      $composableBuilder(column: $table.paperMm, builder: (column) => column);

  GeneratedColumn<String> get rendererMode => $composableBuilder(
    column: $table.rendererMode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get codepage =>
      $composableBuilder(column: $table.codepage, builder: (column) => column);

  GeneratedColumn<int> get bleMtu =>
      $composableBuilder(column: $table.bleMtu, builder: (column) => column);

  GeneratedColumn<int> get chunkDelayMs => $composableBuilder(
    column: $table.chunkDelayMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastTestMs => $composableBuilder(
    column: $table.lastTestMs,
    builder: (column) => column,
  );
}

class $$PrinterProfilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PrinterProfilesTable,
          PrinterProfile,
          $$PrinterProfilesTableFilterComposer,
          $$PrinterProfilesTableOrderingComposer,
          $$PrinterProfilesTableAnnotationComposer,
          $$PrinterProfilesTableCreateCompanionBuilder,
          $$PrinterProfilesTableUpdateCompanionBuilder,
          (
            PrinterProfile,
            BaseReferences<
              _$AppDatabase,
              $PrinterProfilesTable,
              PrinterProfile
            >,
          ),
          PrinterProfile,
          PrefetchHooks Function()
        > {
  $$PrinterProfilesTableTableManager(
    _$AppDatabase db,
    $PrinterProfilesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PrinterProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PrinterProfilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PrinterProfilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> deviceId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> transport = const Value.absent(),
                Value<int> paperMm = const Value.absent(),
                Value<String> rendererMode = const Value.absent(),
                Value<String?> codepage = const Value.absent(),
                Value<int?> bleMtu = const Value.absent(),
                Value<int?> chunkDelayMs = const Value.absent(),
                Value<int?> lastTestMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PrinterProfilesCompanion(
                deviceId: deviceId,
                name: name,
                transport: transport,
                paperMm: paperMm,
                rendererMode: rendererMode,
                codepage: codepage,
                bleMtu: bleMtu,
                chunkDelayMs: chunkDelayMs,
                lastTestMs: lastTestMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String deviceId,
                required String name,
                required String transport,
                Value<int> paperMm = const Value.absent(),
                Value<String> rendererMode = const Value.absent(),
                Value<String?> codepage = const Value.absent(),
                Value<int?> bleMtu = const Value.absent(),
                Value<int?> chunkDelayMs = const Value.absent(),
                Value<int?> lastTestMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PrinterProfilesCompanion.insert(
                deviceId: deviceId,
                name: name,
                transport: transport,
                paperMm: paperMm,
                rendererMode: rendererMode,
                codepage: codepage,
                bleMtu: bleMtu,
                chunkDelayMs: chunkDelayMs,
                lastTestMs: lastTestMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PrinterProfilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PrinterProfilesTable,
      PrinterProfile,
      $$PrinterProfilesTableFilterComposer,
      $$PrinterProfilesTableOrderingComposer,
      $$PrinterProfilesTableAnnotationComposer,
      $$PrinterProfilesTableCreateCompanionBuilder,
      $$PrinterProfilesTableUpdateCompanionBuilder,
      (
        PrinterProfile,
        BaseReferences<_$AppDatabase, $PrinterProfilesTable, PrinterProfile>,
      ),
      PrinterProfile,
      PrefetchHooks Function()
    >;
typedef $$SyncStatesTableCreateCompanionBuilder =
    SyncStatesCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$SyncStatesTableUpdateCompanionBuilder =
    SyncStatesCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$SyncStatesTableFilterComposer
    extends Composer<_$AppDatabase, $SyncStatesTable> {
  $$SyncStatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncStatesTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncStatesTable> {
  $$SyncStatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncStatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncStatesTable> {
  $$SyncStatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SyncStatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncStatesTable,
          SyncState,
          $$SyncStatesTableFilterComposer,
          $$SyncStatesTableOrderingComposer,
          $$SyncStatesTableAnnotationComposer,
          $$SyncStatesTableCreateCompanionBuilder,
          $$SyncStatesTableUpdateCompanionBuilder,
          (
            SyncState,
            BaseReferences<_$AppDatabase, $SyncStatesTable, SyncState>,
          ),
          SyncState,
          PrefetchHooks Function()
        > {
  $$SyncStatesTableTableManager(_$AppDatabase db, $SyncStatesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncStatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncStatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncStatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncStatesCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => SyncStatesCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncStatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncStatesTable,
      SyncState,
      $$SyncStatesTableFilterComposer,
      $$SyncStatesTableOrderingComposer,
      $$SyncStatesTableAnnotationComposer,
      $$SyncStatesTableCreateCompanionBuilder,
      $$SyncStatesTableUpdateCompanionBuilder,
      (SyncState, BaseReferences<_$AppDatabase, $SyncStatesTable, SyncState>),
      SyncState,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$OrgProfilesTableTableManager get orgProfiles =>
      $$OrgProfilesTableTableManager(_db, _db.orgProfiles);
  $$PeriodsTableTableManager get periods =>
      $$PeriodsTableTableManager(_db, _db.periods);
  $$RateConfigsTableTableManager get rateConfigs =>
      $$RateConfigsTableTableManager(_db, _db.rateConfigs);
  $$RateTiersTableTableManager get rateTiers =>
      $$RateTiersTableTableManager(_db, _db.rateTiers);
  $$MeterRoutesTableTableManager get meterRoutes =>
      $$MeterRoutesTableTableManager(_db, _db.meterRoutes);
  $$MetersTableTableManager get meters =>
      $$MetersTableTableManager(_db, _db.meters);
  $$ReadingsTableTableManager get readings =>
      $$ReadingsTableTableManager(_db, _db.readings);
  $$PrintJobsTableTableManager get printJobs =>
      $$PrintJobsTableTableManager(_db, _db.printJobs);
  $$PrinterProfilesTableTableManager get printerProfiles =>
      $$PrinterProfilesTableTableManager(_db, _db.printerProfiles);
  $$SyncStatesTableTableManager get syncStates =>
      $$SyncStatesTableTableManager(_db, _db.syncStates);
}

package dto_test

import (
	"fmt"
	"strings"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/adapters/dto"
)

func TestDTOConvertToEntityValidation(t *testing.T) {
	validDTO := &dto.CreateHomeownerDTO{
		FirstName: "สมชาย",
		LastName:  "สุขใจ",
		HouseNo:   "88/2",
	}
	entity, err := validDTO.ConvertToEntity()
	if err != nil {
		t.Fatalf("expected valid DTO conversion, got err=%v", err)
	}
	if entity.FirstName != "สมชาย" || entity.HouseNo != "88/2" {
		t.Fatalf("unexpected converted entity: %+v", entity)
	}

	invalidDTO := &dto.CreateHomeownerDTO{}
	if _, err := invalidDTO.ConvertToEntity(); err == nil {
		t.Fatalf("expected invalid DTO conversion to return validation error")
	}
}

func TestOfflineSyncBatchDTO_RejectsOver100Readings(t *testing.T) {
	readings := make([]dto.RecordMeterReadingDTO, 101)
	for i := range readings {
		readings[i] = dto.RecordMeterReadingDTO{
			ClientReadingID: fmt.Sprintf("sync-%d", i),
			MeterID:         1,
			PeriodID:        1,
			CurrentMeter:    10,
		}
	}
	batch := &dto.OfflineSyncBatchDTO{Readings: readings}
	_, err := batch.ConvertToEntity()
	if err == nil || !strings.Contains(err.Error(), "100") {
		t.Fatalf("expected OfflineSyncBatchDTO with 101 readings to fail max-100 validation, got err=%v", err)
	}
}

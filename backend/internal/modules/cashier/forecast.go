package cashier

import (
	"fmt"

	"github.com/line/eduhub-backend/pkg/money"
)

// forecastAttendancePct — ожидаемая явка для прогноза, % активных учеников группы (BR-064).
const forecastAttendancePct = 85

// expectedHeads — ожидаемое число присутствующих: 85% активных учеников, округление до целого (половина — вверх).
func expectedHeads(active int64) int64 {
	return (active*forecastAttendancePct + 50) / 100
}

// lessonAmount — сумма за занятие по схеме при heads присутствовавших и пояснение расчёта (CTR-PAY-010).
// Один расчёт для начисления и прогноза (BR-064); ok=false — неизвестный тип схемы.
func lessonAmount(sc *SalaryScheme, heads int64) (money.Somoni, string, bool) {
	switch sc.Type {
	case SchemeFixed:
		return sc.RateDiram, "фиксированная за занятие", true
	case SchemePerHead:
		return sc.RateDiram.MulRatio(heads, 1), fmt.Sprintf("за присутствовавших: %d", heads), true
	case SchemeRevShare:
		perHead := sc.LessonPriceDiram.Percent(int64(sc.Percent))
		return perHead.MulRatio(heads, 1), fmt.Sprintf("%d%% от цены урока × %d", sc.Percent, heads), true
	default:
		return 0, "", false
	}
}

// Package server собирает HTTP-роутер из модулей и middleware.
package server

import (
	"context"
	"log/slog"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/credentials"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/middleware"
	"github.com/line/eduhub-backend/internal/modules/achievements"
	"github.com/line/eduhub-backend/internal/modules/acquiring"
	"github.com/line/eduhub-backend/internal/modules/auditlog"
	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/catalog"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/modules/dictionaries"
	"github.com/line/eduhub-backend/internal/modules/documents"
	"github.com/line/eduhub-backend/internal/modules/feedback"
	"github.com/line/eduhub-backend/internal/modules/files"
	"github.com/line/eduhub-backend/internal/modules/finance"
	"github.com/line/eduhub-backend/internal/modules/homework"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/integrations"
	"github.com/line/eduhub-backend/internal/modules/inventory"
	"github.com/line/eduhub-backend/internal/modules/invites"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/internal/modules/marketplace"
	"github.com/line/eduhub-backend/internal/modules/materials"
	"github.com/line/eduhub-backend/internal/modules/messaging"
	"github.com/line/eduhub-backend/internal/modules/moderation"
	"github.com/line/eduhub-backend/internal/modules/modnotify"
	"github.com/line/eduhub-backend/internal/modules/notify"
	"github.com/line/eduhub-backend/internal/modules/nps"
	"github.com/line/eduhub-backend/internal/modules/overview"
	"github.com/line/eduhub-backend/internal/modules/parent"
	"github.com/line/eduhub-backend/internal/modules/plans"
	"github.com/line/eduhub-backend/internal/modules/profile"
	"github.com/line/eduhub-backend/internal/modules/reminders"
	"github.com/line/eduhub-backend/internal/modules/rewards"
	"github.com/line/eduhub-backend/internal/modules/schedule"
	"github.com/line/eduhub-backend/internal/modules/settings"
	"github.com/line/eduhub-backend/internal/modules/signup"
	"github.com/line/eduhub-backend/internal/modules/sms"
	"github.com/line/eduhub-backend/internal/modules/stories"
	"github.com/line/eduhub-backend/internal/modules/student"
	"github.com/line/eduhub-backend/internal/modules/teacher"
	"github.com/line/eduhub-backend/internal/modules/telegram"
	"github.com/line/eduhub-backend/internal/modules/transfers"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/filestore"
	"github.com/line/eduhub-backend/pkg/httpx"
	"github.com/line/eduhub-backend/pkg/smsgw"
	telegramapi "github.com/line/eduhub-backend/pkg/telegram"
	"gorm.io/gorm"
)

// notFound отдаёт неизвестный маршрут в общем JSON-формате ошибок, а не текстом gin.
func notFound(c *gin.Context) {
	httpx.Fail(c, apierr.New(apierr.CodeNotFound, "Маршрут не найден"))
}

// New собирает gin-движок со всеми маршрутами.
func New(cfg config.Config, db *gorm.DB) *gin.Engine {
	gin.SetMode(gin.ReleaseMode)
	r := gin.New()
	r.Use(middleware.RequestID(), middleware.Logger(), middleware.Recover(), middleware.CORS())
	r.NoRoute(notFound)

	r.GET("/health", func(c *gin.Context) { c.JSON(http.StatusOK, gin.H{"status": "ok"}) })

	rec := audit.New()
	idem := idempotency.New(db)
	tokens := auth.NewTokenService(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL)

	// Публичные маршруты (вход, OTP, каталог) — под ограничением частоты по IP (security.md, ADR 0023).
	public := r.Group("", middleware.RateLimit(60))

	authSvc := auth.NewService(db, auth.NewRepository(db), tokens, rec, cfg.BcryptCost)
	auth.NewHandler(authSvc).Register(public)

	// Мобильный контур (ТЗ v2.5): аккаунт по телефону + членства + вход по OTP.
	// SMS кода входа — платформенный расход (A3): шлюз из конфига, иначе лог-заглушка (dev/тест).
	var smsSender identity.SmsSender = identity.LogSender{ShowCode: !cfg.IsProd()}
	if cfg.Integrations.SMSGatewayURL != "" {
		smsSender = identity.NewGatewaySender(smsgw.New(cfg.Integrations.SMSGatewayURL, cfg.Integrations.SMSGatewayLogin, cfg.Integrations.SMSGatewayPassword))
	}
	identitySvc := identity.NewService(identity.NewRepository(db), tokens, smsSender, rec)
	guardians := identity.NewRepository(db) // проверка опеки для модулей кабинета родителя
	identityH := identity.NewHandler(identitySvc)
	identityH.RegisterPublic(public)                                              // /auth/otp/*
	identityH.RegisterSelect(public.Group("", auth.MembershipMiddleware(tokens))) // /auth/membership: токен выбора или сессии

	// Публичный каталог филиалов и заявки на пробный урок (LRN-CAT-010, CTR-CRM-010).
	catalogH := catalog.NewHandler(catalog.NewService(catalog.NewRepository(db), rec))
	catalogH.RegisterPublic(public) // /catalog/*

	// Заявка центра на подключение (PLT-CTR-070): публичная форма без аккаунта.
	signupSvc := signup.NewService(signup.NewRepository(db), rec)
	signup.NewHandler(signupSvc).RegisterPublic(public)

	// Защищённые маршруты: требуется валидный токен.
	api := r.Group("/", auth.Middleware(tokens))

	// Общий гейт записи центра (BR-034, BR-012): мутирующие запросы к /centers/:id/... отклоняются,
	// если подписка истекла (read_only/suspended) или центр заблокирован. SuperAdmin не ограничен
	// (платформа выставляет счёт и разблокирует центр). Применяется до регистрации маршрутов модулей.
	gateRepo := centers.NewRepository(db)
	centerWritable := func(ctx context.Context, id int64) (bool, error) {
		status, sub, found, err := gateRepo.WriteState(ctx, id)
		if err != nil {
			return false, err
		}
		if !found {
			return true, nil // несуществующий центр — пусть обработчик вернёт NOT_FOUND
		}
		return centers.CenterWritable(status, sub), nil
	}
	api.Use(middleware.CenterWritable(centerWritable))
	// Владелец истёкшего/заблокированного центра видит только раздел «Баланс и счета» (BR-034).
	api.Use(middleware.CenterOwnerSettlementOnly(centerWritable))
	// Область данных по филиалу сотрудника (BR-038): admin/cashier видят только свой филиал.
	api.Use(access.CenterScope(db))
	// Режим поддержки (PLT-CTR-050, BR-022): SuperAdmin в кабинете центра — по сессии, только чтение, без финансов.
	api.Use(access.SupportGate(db, func() time.Time { return time.Now().UTC() }))

	identityH.RegisterProtected(api) // /me
	catalogH.RegisterProtected(api)  // управление заявками центра

	dictionaries.NewHandler(dictionaries.NewService(db)).Register(api)

	// Журнал аудита платформы (PLT-AUD-010/020): чтение неизменяемого audit_log с поиском и фильтрами.
	auditlog.NewHandler(auditlog.NewService(auditlog.NewRepository(db))).Register(api)

	// Настройки платформы (ключ-значение, allow-list): возраст самостоятельного входа ребёнка и т.п.
	settings.NewHandler(settings.NewService(settings.NewRepository(db), rec)).Register(api)

	// Пер-центровые тумблеры интеграций (PLT-CTR-040): SuperAdmin включает/выключает SMS/Telegram/
	// Push/эквайринг для каждого центра; отправители спрашивают IsEnabled.
	integrationsSvc := integrations.NewService(integrations.NewRepository(db), rec)
	integrations.NewHandler(integrationsSvc).Register(api)

	plansSvc := plans.NewService(plans.NewRepository(db), rec)
	plans.NewHandler(plansSvc).Register(api)

	centersSvc := centers.NewService(centers.NewRepository(db), rec)
	// Подключение центра (PLT-CTR-020) выдаёт владельцу доступ через auth (инъекция вместо цикла).
	centersSvc.SetAdminProvisioner(authSvc)
	centers.NewHandler(centersSvc).Register(api)

	// Очередь заявок на подключение у SuperAdmin (PLT-CTR-070): одобрение создаёт центр (PLT-CTR-020).
	signupSvc.SetConnector(centersSvc)
	signup.NewHandler(signupSvc).RegisterAdmin(api)

	// Денежное ядро: счета/оплата/смена тарифа и баланс/овердрафт.
	billingSvc := billing.NewService(billing.NewRepository(db), rec, idem)
	billing.NewHandler(billingSvc).Register(api)

	financeSvc := finance.NewService(finance.NewRepository(db), centersSvc, billingSvc, rec, idem)
	finance.NewHandler(financeSvc).Register(api)

	// Маркетплейс методик: передача курса при оплате счёта подключается в billing через granter.
	marketplaceSvc := marketplace.NewService(marketplace.NewRepository(db), billingSvc, rec)
	billingSvc.SetCourseGranter(marketplaceSvc)
	marketplace.NewHandler(marketplaceSvc).Register(api)
	// Домашние задания (LRN-TCH-050, BR-047); копирование ДЗ курса в группу при прикреплении (BR-042).
	// Файловое хранилище (ADR 0019): предподписанная загрузка/скачивание. S3-совместимое при заданном
	// S3_ENDPOINT, иначе стаб-бэкенд (dev/тест). Ошибка инициализации S3 — откат на стаб, сервер стартует.
	var storage filestore.Storage = filestore.StubStorage{}
	if cfg.Integrations.S3Endpoint != "" {
		if s3, err := filestore.NewS3Storage(cfg.Integrations.S3Config()); err != nil {
			slog.Error("s3 storage init failed, falling back to stub", "error", err)
		} else {
			storage = s3
		}
	}
	filesSvc := files.NewService(files.NewRepository(db), storage, rec)
	homeworkSvc := homework.NewService(homework.NewRepository(db), guardians, filesSvc)
	marketplaceSvc.SetHomeworkCopier(homeworkSvc)
	marketplaceSvc.SetFileLinker(filesSvc) // обложки курсов из хранилища (ADR 0019)
	homework.NewHandler(homeworkSvc).Register(api)
	// Достижения учеников по итогам месяца (LRN-PRN-050, BR-052); расчёт — плановая задача воркера.
	achievements.NewHandler(achievements.NewService(achievements.NewRepository(db), guardians)).Register(api)

	// SMS-пакеты: каталог, начисление (с баланса/вручную/бонус), история продаж.
	sms.NewHandler(sms.NewService(sms.NewRepository(db), rec, idem)).Register(api)

	// Модерация каталога: очередь заявок филиалов и решения; подача заявок из кабинета центра.
	moderationSvc := moderation.NewService(moderation.NewRepository(db), rec)
	if cfg.Integrations.GeocoderURL != "" {
		moderationSvc.SetGeocoder(moderation.NewHTTPGeocoder(cfg.Integrations.GeocoderURL, cfg.Integrations.GeocoderKey))
	}
	moderation.NewHandler(moderationSvc).Register(api)

	// Дашборд платформы (PLT-DSH-010): KPI и виджет «Требует внимания» поверх агрегатов centers и moderation.
	overview.NewHandler(overview.NewService(centersSvc, moderationSvc)).Register(api)

	// Кабинет центра: профиль, сотрудники, ученики, группы, расписание, дашборд, выдача доступа.
	creds := credentials.New(cfg.BcryptCost)
	cabinetSvc := cabinet.NewService(cabinet.NewRepository(db), centersSvc, creds, rec)
	// Подключение центра создаёт пустой профиль через cabinet (инъекция вместо цикла centers↔cabinet).
	centersSvc.SetProfileInitializer(cabinetSvc)
	cabinet.NewHandler(cabinetSvc).Register(api)

	// Электронный журнал: занятия, посещаемость, смены, баллы за успехи, тесты.
	journalSvc := journal.NewService(journal.NewRepository(db), rec)
	journalSvc.SetIdempotency(idem)
	journal.NewHandler(journalSvc).Register(api)
	// Аудитории и исключения расписания (CTR-SCH-010): каникулы, переносы, замены на период.
	schedule.NewHandler(schedule.NewService(schedule.NewRepository(db), journalSvc, rec)).Register(api)

	// Касса центра и зарплаты (изолированы от платформы, BR-022). Хук списывает оплаченные уроки
	// и начисляет зарплату при «Проведён» занятия — внедряется в журнал.
	cashierRepo := cashier.NewRepository(db)
	cashierSvc := cashier.NewService(cashierRepo, rec, idem)
	// Ключ secretbox для реквизитов выплат зарплаты (BR-054, NFR-SEC-040) — тот же мастер-ключ, что у эквайринга.
	cashierSvc.SetSecretKey(cfg.AcquiringKey)
	cashier.NewHandler(cashierSvc).Register(api)
	// Заказы наград каталога центра (CTR-CIN-020, BR-055): баллы — лотами кассы, идемпотентный обмен.
	rewardsSvc := rewards.NewService(rewards.NewRepository(db), guardians, cashierSvc, rec, idem)
	rewardsSvc.SetFileLinker(filesSvc) // imageUrl наград (ADR 0019)
	rewards.NewHandler(rewardsSvc).Register(api)
	// Заявки родителей о переводе (CTR-FIN-065, BR-053): подтверждение создаёт p2p-платёж кассы.
	transfers.NewHandler(transfers.NewService(transfers.NewRepository(db), guardians, cashierSvc, rec, idem)).Register(api)
	journalSvc.SetConductHook(cashier.NewHook(cashierRepo, rec))
	// Прогноз дохода преподавателя берёт его расписание из журнала (BR-064).
	cashierSvc.SetSchedule(journalSvc)
	// Баллы лотами (CTR-FIN-030): начисление из журнала и кабинета создаёт лот через cashier.
	journalSvc.SetPointsGranter(cashierSvc)
	cabinetSvc.SetPointsGranter(cashierSvc)
	cabinetSvc.SetFileLinker(filesSvc) // imageUrl наград в кабинете (ADR 0019)

	// Эквайринг центра (INT-ACQ-010): публичный вебхук + управление подключениями. Платёж из вебхука
	// создаётся через cashier от системного актора.
	acqH := acquiring.NewHandler(acquiring.NewService(acquiring.NewRepository(db), guardians, cashierSvc, idem, rec, cfg.AcquiringKey))
	// Вебхук — на отдельном лимите с запасом под всплески ретраев провайдера (свой счётчик, не общий с
	// /auth и /catalog). Многоэкземплярный лимит — через Redis (ADR 0023), пока память процесса.
	acqH.RegisterPublic(r.Group("", middleware.RateLimit(300)))
	acqH.RegisterProtected(api)

	files.NewHandler(filesSvc).Register(api)
	// Нефискальные PDF-документы (BR-061): квитанции, счета и акты, справки о выплатах, договор с родителем.
	documents.NewHandler(documents.NewService(documents.NewRepository(db), guardians, rec)).Register(api)
	// Профиль пользователя (SYS-ACC-050): личные файлы вне квоты центра, смена телефона по коду, пароль сотрудника.
	profile.NewHandler(profile.NewService(profile.NewRepository(db), storage), identitySvc, authSvc).Register(api)

	// Ядро уведомлений (INT-NTF-010): событие → сообщение на языке получателя. Каналы включаются
	// пер-центровым тумблером (integrations). SMS-канал активен при настроенном шлюзе; Telegram/Push
	// требуют привязки чата/устройства (не смоделирована) — пока не регистрируются как живые каналы.
	notifyChannels := map[string]notify.Channel{"log": notify.LogChannel{}}
	if cfg.Integrations.SMSGatewayURL != "" {
		notifyChannels["sms"] = notify.NewSMSChannel(smsgw.New(cfg.Integrations.SMSGatewayURL, cfg.Integrations.SMSGatewayLogin, cfg.Integrations.SMSGatewayPassword))
	}
	// Telegram: привязка чата (вебхук бота) + живой канал доставки. Включается при заданном токене.
	if cfg.Integrations.TelegramBotToken != "" {
		tgRepo := telegram.NewRepository(db)
		idRepo := identity.NewRepository(db)
		tgSvc := telegram.NewService(tgRepo, idRepo.AccountIDByDigits)
		telegram.NewHandler(tgSvc, cfg.Integrations.TelegramWebhookSecret).RegisterPublic(r.Group("", middleware.RateLimit(120)))
		notifyChannels["telegram"] = notify.NewTelegramChannel(telegramapi.New(cfg.Integrations.TelegramBotToken), tgSvc.Resolve)
	}
	notifySvc := notify.NewService(notify.NewRepository(db), notifyChannels, rec)
	notifySvc.SetGate(integrationsSvc.IsEnabled)
	notify.NewHandler(notifySvc).Register(api)
	// Комментарий к отметке: уведомление родителю, сигнал центру о замечании (BR-063).
	journalSvc.SetNotifier(notifySvc)
	// Оценки занятия, курса и центра (LRN-PRN-040, BR-051); тревога директору — через notify.
	feedback.NewHandler(feedback.NewService(feedback.NewRepository(db), guardians, notifySvc)).Register(api)
	// Приглашения в штат (BR-041, SYS-ACC-040): резерв места по лимиту, права — после принятия.
	invites.NewHandler(invites.NewService(invites.NewRepository(db), rec)).Register(api)
	// Личные сообщения (LRN-CHT-010, BR-049): только участники диалога, текст не логируется.
	messaging.NewHandler(messaging.NewService(messaging.NewRepository(db), storage, notifySvc, idem)).Register(api)

	// Напоминания об оплате (PLT-BIL-060): доставка владельцу через notify по включённому каналу,
	// аккаунт резолвится по телефону центра. Планировщик дергает billing.RemindOverdue (cmd/worker).
	billingSvc.SetReminderSender(reminders.NewNotifySender(notifySvc, identity.NewRepository(db).AccountIDByDigits, []string{"telegram", "sms"}))

	// Уведомления о решениях модерации (PLT-MOD-030): владельцу центра через notify по включённому каналу,
	// аккаунт резолвится по телефону центра. Доставка best-effort — не влияет на само решение модерации.
	moderationSvc.SetNotifier(modnotify.NewSender(notifySvc, identity.NewRepository(db).AccountIDByDigits, []string{"telegram", "sms"}))

	// Инвентарь центра (CTR-AST-010): реестр активов и выдача/возврат; включается модулем тарифа.
	inventory.NewHandler(inventory.NewService(inventory.NewRepository(db), rec)).Register(api)

	// Кабинет ученика (LRN-PRN-030, role=student): расписание и оценивание тестов — из журнала.
	studentSvc := student.NewService(student.NewRepository(db), journalSvc, journalSvc, cashierSvc)
	materialsSvc := materials.NewService(materials.NewRepository(db), filesSvc, notifySvc)
	materials.NewHandler(materialsSvc).Register(api)
	studentSvc.SetMaterials(materialsSvc)
	student.NewHandler(studentSvc).Register(api)

	// Кабинет преподавателя (LRN-TCH-010/020, role=teacher): /me/teacher/* поверх журнала.
	teacher.NewHandler(journalSvc, cashierSvc).Register(api)
	// История урока (LRN-TCH-060): преподаватель пишет в окне отметок, группа и родители читают и реагируют.
	stories.NewHandler(stories.NewService(stories.NewRepository(db), journalSvc)).Register(api)

	// Кабинет родителя (LRN-PRN-020, role=parent): дети и их финансы/расписание — данные ребёнка из student.
	parent.NewHandler(parent.NewService(parent.NewRepository(db), studentSvc)).Register(api)

	// Оценка качества уроков (LRN-PRN-040): ученик/родитель ставят 1–5 звёзд; директор видит оценки
	// и тревожные сигналы (≤3, CTR-ANL-010) через GET /centers/{id}/nps.
	nps.NewHandler(nps.NewService(nps.NewRepository(db))).Register(api)

	return r
}

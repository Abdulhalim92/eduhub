import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../l10n/app_strings.dart';

/// Лист «Как работать в кабинете»: четыре шага для преподавателя.
void showTeacherQuickGuide(BuildContext context, AppStrings s) {
  final cs = Theme.of(context).colorScheme;
  final steps = [
    (
      icon: Icons.play_lesson_outlined,
      title: s.tr3(
        '1. Проведите урок в 3 шага',
        '1. Дарсро дар 3 қадам гузаронед',
        '1. Run a lesson in 3 steps',
      ),
      body: s.tr3(
        'Откройте карточку урока → нажмите «Начать урок» → отметьте посещаемость, оценки и тему → нажмите «Закончить урок».',
        'Корти дарсро кушоед → «Оғози дарс»-ро пахш кунед → ҳозиршавӣ ва баҳоро қайд кунед → «Анҷоми дарс».',
        'Open a lesson card → tap Start lesson → record attendance, grades, and topic → Finish lesson.',
      ),
    ),
    (
      icon: Icons.view_week_outlined,
      title: s.tr3(
        '2. Расписание по всем центрам',
        '2. Ҷадвал дар ҳамаи марказҳо',
        '2. Cross-center schedule',
      ),
      body: s.tr3(
        'Кнопка «Всё расписание» показывает неделю списком или таймлайном, сразу подсвечивая свободные окна и накладки между центрами.',
        'Тугмаи «Ҷадвали пурра» ҳафтаро бо рӯйхат ё таймлайн нишон медиҳад.',
        'Full schedule shows week agenda or timeline, highlighting free windows and center overlaps.',
      ),
    ),
    (
      icon: Icons.rate_review_outlined,
      title: s.tr3(
        '3. Проверка ДЗ и тестов',
        '3. Санҷиши вазифа ва тестҳо',
        '3. Homework & test grading',
      ),
      body: s.tr3(
        'Раздел «На проверке» собирает все сданные работы учеников в одном месте. Новые материалы, ДЗ и тесты добавляются во вкладке «Материалы».',
        'Бахши «Барои санҷиш» ҳамаи корҳои супоридашударо ҷамъ мекунад.',
        'Review queue gathers all student submissions. Create new materials, homework and tests in Materials.',
      ),
    ),
    (
      icon: Icons.apartment_outlined,
      title: s.tr3(
        '4. Переключение центра и доходы',
        '4. Ивази марказ ва даромад',
        '4. Switch centers & income',
      ),
      body: s.tr3(
        'Если вы ведёте в нескольких центрах, нажмите на название центра вверху экрана. Начисления и прогнозы — в Профиле, раздел «Доходы».',
        'Агар дар якчанд марказ кор кунед, ба номи марказ дар боло пахш кунед. Ҳисобкуниҳо дар Профил, бахши «Даромад» аст.',
        'Tap the center title at the top to switch centers. Accruals and forecasts are in Profile, Income.',
      ),
    ),
  ];

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.tr3(
                'Как работать в кабинете',
                'Дастури кории омӯзгор',
                'Quick workspace guide',
              ),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            for (final st in steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: ctx.infoBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(st.icon, size: 19, color: cs.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            st.title,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            st.body,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: ctx.inkSubtle,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.tr3('Понятно', 'Фаҳмо', 'Got it')),
            ),
          ],
        ),
      ),
    ),
  );
}

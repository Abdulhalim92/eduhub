// Данные демо-мира преподавателя, перенесённые из моков мобильного приложения (mobile/lib/data/repositories:
// mock_seed_courses.dart, mock_seed_groups.dart, mock_seed_catalog.dart, mock_seed_people.dart, награды
// mock_edu_repository.dart). Тексты и числа как в mobile/; отличия перечислены в README сидера.

package main

// mmat — материал урока: тип mobile/, название, подпись «PDF · 1,2 МБ».
type mmat struct{ typ, name, meta string }

type mles struct {
	title string
	mats  []mmat
}

type mmod struct {
	title   string
	lessons []mles
}

// mq — вопрос теста mobile/: single, multi, bool, short, match, essay.
type mq struct {
	kind    string
	text    string
	options []string
	correct []int
	truth   bool
	answers []string
}

type mtest struct {
	title string
	qs    []mq
}

// mcourse — курс: личный курс преподавателя (personal) или курс каталога центра 1; allowed — у преподавателя
// есть разрешение на курс каталога (BR-043).
type mcourse struct {
	key, title, desc, direction, cover string
	personal, allowed                  bool
	modules                            []mmod
	test                               *mtest
}

func mm(typ, name, meta string) mmat { return mmat{typ, name, meta} }

func single(t string, o []string, c int) mq {
	return mq{kind: "single", text: t, options: o, correct: []int{c}}
}

func multi(t string, o []string, c ...int) mq {
	return mq{kind: "multi", text: t, options: o, correct: c}
}

func truth(t string, v bool) mq { return mq{kind: "bool", text: t, truth: v} }

func short(t string, a ...string) mq { return mq{kind: "short", text: t, answers: a} }

const (
	dirIT      = "IT и программирование"
	dirMath    = "Математика"
	dirLang    = "Языки"
	dirChess   = "Шахматы"
	coverCode  = "cover_code_laptop.jpg"
	coverWeb   = "cover_web_dev.jpg"
	coverBooks = "cover_books_stack.jpg"
	coverLib   = "cover_library_shelf.jpg"
	coverClass = "cover_classroom.jpg"
	coverChess = "cover_chess_board.jpg"
	coverLab   = "cover_science_lab.jpg"
)

var mathTest = &mtest{"Математика: уравнения и функции", []mq{
	single("Чему равен дискриминант уравнения x² − 5x + 6 = 0?", []string{"1", "5", "25"}, 0),
	multi("Какие числа — корни x² − 5x + 6 = 0?", []string{"1", "2", "3", "6"}, 1, 2),
	truth("Если D < 0, уравнение не имеет действительных корней.", true),
	{kind: "match", text: "Сопоставьте функции и графики"},
	short("Сколько корней у уравнения x² = 0?", "1", "один", "одно"),
	{kind: "essay", text: "Опишите алгоритм решения квадратного уравнения через дискриминант."},
}}

var mathModules = []mmod{
	{"Уравнения", []mles{
		{"Квадратные уравнения", []mmat{mm("pdf", "Теория: дискриминант", "PDF · 1,4 МБ"), mm("homework", "Домашнее: 10 уравнений", "Домашнее задание")}},
		{"Системы уравнений", []mmat{mm("note", "Конспект: Системы уравнений", "Конспект"), mm("pdf", "Учебник: Системы уравнений", "PDF · 2,1 МБ"), mm("practice", "Практика: Системы уравнений", "Практика на уроке")}},
	}},
	{"Неравенства и функции", []mles{
		{"Неравенства", []mmat{mm("note", "Конспект: Неравенства", "Конспект"), mm("video", "Видео: Неравенства", "Видео · 11 мин"), mm("homework", "Домашнее: Неравенства", "Домашнее задание"), mm("quiz", "Математика: уравнения и функции", "Итоговый тест")}},
	}},
}

var englishModules = []mmod{
	{"Грамматика", []mles{
		{"Present tenses", []mmat{mm("note", "Конспект: Present Simple", "Конспект"), mm("homework", "Упражнение: Present Simple", "Домашнее задание")}},
		{"Past tenses", []mmat{mm("note", "Конспект: Past Simple", "Конспект"), mm("audio", "Аудио: диалог в прошедшем времени", "Аудио · 4 мин")}},
	}},
	{"Чтение", []mles{
		{"Reading strategies", []mmat{mm("pdf", "Текст: короткие истории", "PDF · 0,6 МБ"), mm("homework", "Задание: пересказ", "Домашнее задание")}},
	}},
}

// mobileCourses — 13 курсов mobile/: 4 личных (101–104) и 9 курсов каталогов центров, перенесённых в каталог центра 1.
var mobileCourses = []mcourse{
	{key: "c101", title: "Python: от переменных до функций", desc: "Базовый курс для подростков: синтаксис, циклы, списки, функции.", direction: dirIT, cover: coverCode, personal: true,
		modules: []mmod{
			{"Основы языка", []mles{
				{"Переменные и типы", []mmat{mm("pdf", "Конспект: переменные", "PDF · 0,8 МБ"), mm("video", "Видео: первая программа", "Видео · 12 мин")}},
				{"Циклы for и while", []mmat{mm("pdf", "Конспект: циклы", "PDF · 1,2 МБ"), mm("video", "Видео: цикл for на примерах", "Видео · 15 мин"), mm("practice", "Практика: таблица умножения", "Практика на уроке"), mm("quiz", "Python: переменные, циклы и функции", "Итоговый тест")}},
			}},
			{"Функции и данные", []mles{
				{"Функции", []mmat{mm("slides", "Презентация: что такое функция", "Презентация · 14 слайдов"), mm("homework", "Домашнее: функция-калькулятор", "Домашнее задание")}},
				{"Списки и словари", []mmat{mm("link", "Шпаргалка по спискам", "Ссылка"), mm("video", "Видео: словари за 10 минут", "Видео · 10 мин"), mm("homework", "Домашнее: учёт оценок в словаре", "Домашнее задание")}},
			}},
		},
		test: &mtest{"Python: переменные, циклы и функции", []mq{
			single("Какой тип у значения 3.14 в Python?", []string{"int", "float", "str"}, 1),
			multi("Какие из перечисленных — циклы?", []string{"for", "while", "if", "def"}, 0, 1),
			truth("Индексация списков в Python начинается с нуля.", true),
			short("Как называется функция вывода на экран?", "print"),
			{kind: "essay", text: "Объясните своими словами, чем цикл for отличается от while."},
		}}},
	{key: "c102", title: "Математика 9 класс: уравнения", desc: "Квадратные уравнения и системы, подготовка к НЦТ.", direction: dirMath, cover: coverBooks, personal: true, modules: mathModules, test: mathTest},
	{key: "c103", title: "English: grammar and reading", desc: "Грамматика уровней A2–B2 и работа с текстом.", direction: dirLang, cover: coverLib, personal: true, modules: englishModules,
		test: &mtest{"English: grammar check", []mq{
			single("Choose the correct form: She ___ to school every day.", []string{"go", "goes", "going"}, 1),
			multi("Which verbs are irregular?", []string{"go", "play", "buy", "watch"}, 0, 2),
			truth("\"Have you ever been to Khujand?\" uses Present Perfect.", true),
		}}},
	{key: "c104", title: "Веб-разработка: HTML и CSS", desc: "Архивный курс: разметка, стили и простая вёрстка.", direction: dirIT, cover: coverWeb, personal: true,
		modules: []mmod{{"Разметка и стили", []mles{
			{"Семантические теги", []mmat{mm("link", "Справочник HTML", "Ссылка"), mm("practice", "Практика: страница-визитка", "Практика на уроке")}},
			{"Grid-раскладка", []mmat{mm("note", "Конспект: Grid-раскладка", "Конспект"), mm("slides", "Презентация: Grid-раскладка", "Презентация · 10 слайдов")}},
		}}}},
	{key: "c201", title: "Математика 9 класс: уравнения", desc: "Квадратные уравнения и системы, подготовка к НЦТ.", direction: dirMath, cover: coverBooks, allowed: true, modules: mathModules, test: mathTest},
	{key: "c202", title: "Основы программирования (методкурс центра)", desc: "Единая программа для младших групп.", direction: dirIT, cover: coverClass, allowed: true,
		modules: []mmod{
			{"Алгоритмы", []mles{
				{"Алгоритмы и блок-схемы", []mmat{mm("note", "Конспект: алгоритмы", "Конспект"), mm("homework", "Задание: блок-схема", "Домашнее задание")}},
				{"Переменные и ввод данных", []mmat{mm("pdf", "Памятка: типы данных", "PDF · 0,5 МБ"), mm("practice", "Практика: калькулятор", "Практика на уроке")}},
			}},
			{"Управление", []mles{
				{"Условия и циклы", []mmat{mm("slides", "Презентация: условия", "Презентация · 12 слайдов"), mm("homework", "Задание: угадай число", "Домашнее задание")}},
			}},
		},
		test: &mtest{"Основы программирования: итоговый тест", []mq{
			single("Что такое алгоритм?", []string{"последовательность шагов", "переменная", "цикл"}, 0),
		}}},
	{key: "c203", title: "Шахматы: тактика и эндшпиль", desc: "Основные тактические приёмы и простые эндшпили.", direction: dirChess, cover: coverChess, allowed: true,
		modules: []mmod{
			{"Тактика", []mles{
				{"Двойной удар", []mmat{mm("pdf", "Разбор: двойной удар", "PDF · 0,9 МБ"), mm("practice", "Практика: 10 позиций", "Практика на уроке")}},
				{"Связка и вскрытый шах", []mmat{mm("video", "Видео: связка", "Видео · 9 мин"), mm("homework", "Задание: найти связку", "Домашнее задание")}},
			}},
			{"Эндшпиль", []mles{
				{"Пешечные окончания", []mmat{mm("note", "Конспект: оппозиция", "Конспект")}},
			}},
		}},
	{key: "c204", title: "English: grammar and reading", desc: "Грамматика уровней A2–B2 и работа с текстом.", direction: dirLang, cover: coverLib,
		modules: []mmod{{"Грамматика", []mles{
			{"Present tenses", []mmat{mm("note", "Конспект: Present Simple", "Конспект"), mm("homework", "Упражнение: Present Simple", "Домашнее задание")}},
			{"Past tenses", []mmat{mm("note", "Конспект: Past Simple", "Конспект")}},
		}}},
		test: &mtest{"English: grammar check", []mq{single("Choose the correct form: She ___ to school every day.", []string{"go", "goes", "going"}, 1)}}},
	{key: "c205", title: "Русский язык: орфография и грамматика", desc: "Орфография, части речи и пунктуация простого предложения.", direction: dirLang, cover: coverLib, allowed: true,
		modules: []mmod{{"Орфография", []mles{
			{"Безударные гласные", []mmat{mm("note", "Конспект: безударные гласные", "Конспект"), mm("homework", "Упражнение: 20 слов", "Домашнее задание")}},
			{"Части речи", []mmat{mm("pdf", "Таблица: части речи", "PDF · 0,4 МБ")}},
		}}}},
	{key: "c206", title: "Веб-разработка: HTML, CSS и JavaScript", desc: "Вёрстка и сценарии для начинающих: семантическая разметка, Grid и основы JavaScript.", direction: dirIT, cover: coverWeb, allowed: true,
		modules: []mmod{
			{"Разметка и стили", []mles{
				{"Вёрстка: семантические теги", []mmat{mm("link", "Справочник HTML", "Ссылка"), mm("practice", "Практика: страница-визитка", "Практика на уроке")}},
				{"Grid-раскладка", []mmat{mm("note", "Конспект: Grid-раскладка", "Конспект"), mm("slides", "Презентация: Grid-раскладка", "Презентация · 10 слайдов"), mm("practice", "Практика: Grid-раскладка", "Практика на уроке")}},
			}},
			{"Сценарии", []mles{
				{"Основы JavaScript", []mmat{mm("note", "Конспект: Основы JavaScript", "Конспект"), mm("video", "Видео: Основы JavaScript", "Видео · 13 мин"), mm("homework", "Домашнее: Основы JavaScript", "Домашнее задание")}},
			}},
		}},
	{key: "c301", title: "Робототехника: Arduino", desc: "Знакомство с платой Arduino, датчиками и моторами.", direction: dirIT, cover: coverLab, allowed: true,
		modules: []mmod{{"Плата и датчики", []mles{
			{"Знакомство с Arduino", []mmat{mm("pdf", "Схема платы", "PDF · 1,1 МБ"), mm("video", "Видео: первая прошивка", "Видео · 8 мин")}},
			{"Датчики и моторы", []mmat{mm("note", "Конспект: подключение датчиков", "Конспект"), mm("practice", "Практика: мигающий светодиод", "Практика на уроке"), mm("quiz", "Робототехника: первая прошивка", "Итоговый тест")}},
		}}},
		test: &mtest{"Робототехника: первая прошивка", []mq{
			single("Какая функция в Arduino выполняется один раз при запуске?", []string{"loop()", "setup()", "main()"}, 1),
			truth("Светодиод нужно подключать через резистор.", true),
		}}},
	{key: "c303", title: "Python: задачи и олимпиады", desc: "Задачи по вводу-выводу, циклам и массивам для подготовки к олимпиадам.", direction: dirIT, cover: coverCode,
		modules: []mmod{{"Задачи", []mles{
			{"Ввод-вывод и условия", []mmat{mm("pdf", "Разбор: 5 задач", "PDF · 0,7 МБ"), mm("homework", "Задачи: 1–10", "Домашнее задание")}},
			{"Циклы и массивы", []mmat{mm("note", "Конспект: массивы", "Конспект"), mm("homework", "Задачи: 11–20", "Домашнее задание")}},
		}}},
		test: &mtest{"Python: олимпиадный тур", []mq{single("Сложность двоичного поиска в отсортированном массиве?", []string{"O(n)", "O(log n)", "O(1)"}, 1)}}},
	{key: "c302", title: "Английский язык: A1–A2", desc: "Базовый курс для начинающих: алфавит, времена, диалоги.", direction: dirLang, cover: coverClass, allowed: true,
		modules: []mmod{{"Словарь и времена", []mles{
			{"Алфавит и звуки", []mmat{mm("audio", "Аудио: алфавит", "Аудио · 6 мин")}},
			{"Present Simple", []mmat{mm("note", "Конспект: Present Simple", "Конспект"), mm("homework", "Упражнение: Present Simple", "Домашнее задание"), mm("quiz", "English A1: grammar", "Итоговый тест")}},
		}}},
		test: &mtest{"English A1: grammar", []mq{
			single("She ___ to school every day.", []string{"goes", "go", "going"}, 0),
			single("Choose the correct article: ___ apple", []string{"an", "a", "the"}, 0),
		}}},
}

// mgroup — группа mobile/. Время занятий сдвинуто относительно mobile/, чтобы не пересекаться с прежними
// группами демо-преподавателя; шкала оценок — шкала центра (5), колонки шкалы у группы нет.
type mgroup struct {
	name, course string // course — ключ mcourse
	subject      string // ключ программы тем mobileTopics
	days         string
	start        string
	dur, size    int
	priceSomoni  int64
	scheme       demoScheme
	// substitution — группа другого преподавателя: demo_teacher ведёт её по замене на период (CTR-SCH-010).
	substitution bool
}

var mobileGroups = []mgroup{
	{"Python Junior A2", "c101", "python", "0,2,4", "14:00", 90, 8, 400, demoScheme{typ: "perhead", rate: 2000}, false},
	{"Алгебра 9-класс Профи", "c201", "math", "1,3,5", "18:00", 90, 6, 450, demoScheme{typ: "fixed", rate: 8500}, false},
	{"Web Frontend Start", "c206", "web", "0,3", "19:45", 90, 5, 400, demoScheme{typ: "revshare", percent: 40, lessonPrice: 4000}, true},
	{"Робототехника Arduino", "c301", "robotics", "0,2", "11:00", 90, 7, 500, demoScheme{typ: "perhead", rate: 2500}, false},
	{"Python Kids", "c202", "python", "1,3", "13:30", 90, 6, 350, demoScheme{typ: "fixed", rate: 12000}, false},
	{"English A1–A2", "c302", "english", "0,2,4", "12:30", 90, 9, 350, demoScheme{typ: "revshare", percent: 35, lessonPrice: 3500}, false},
	{"English B1", "c103", "english", "1,3", "10:00", 90, 5, 380, demoScheme{typ: "perhead", rate: 2600}, true},
}

// mobileTopics — программы тем по предметам (mock_seed_catalog.dart): тема занятия и текст задания.
var mobileTopics = map[string][][2]string{
	"python": {
		{"Переменные и типы данных", "Создайте переменные разных типов и выведите их тип функцией type()."},
		{"Условия if/elif/else", "Напишите программу, которая по возрасту определяет категорию билета."},
		{"Циклы for и while", "Выведите таблицу умножения на 7 и сумму чисел от 1 до 100."},
		{"Списки и срезы", "Отсортируйте список оценок и выведите три лучшие."},
		{"Функции", "Напишите функцию calc(a, b, op) и три теста к ней."},
		{"Словари", "Подсчитайте частоту слов в предложении с помощью словаря."},
		{"Работа с файлами", "Прочитайте текстовый файл и посчитайте число строк."},
		{"Мини-проект: угадай число", "Сделайте игру «Угадай число» с подсказками «больше/меньше»."},
	},
	"web": {
		{"Семантические теги HTML", "Сверстайте страницу о себе с header, main и footer."},
		{"Селекторы и каскад CSS", "Оформите карточку товара тремя разными селекторами."},
		{"Flexbox", "Сделайте горизонтальное меню на flexbox, адаптивное на узком экране."},
		{"Grid-раскладка", "Выстройте галерею из 6 фото на CSS Grid."},
		{"Основы JavaScript", "Напишите функцию, которая считает сумму цен в корзине."},
		{"DOM и события", "Добавьте кнопку, меняющую тему сайта светлая/тёмная."},
		{"Формы и проверка ввода", "Сделайте форму входа с проверкой email и пароля."},
		{"Проект: лендинг центра", "Соберите лендинг учебного центра из трёх блоков."},
	},
	"math": {
		{"Дроби и проценты", "Решите 10 задач на проценты из сборника."},
		{"Линейные уравнения", "Решите уравнения № 1–12 и проверьте подстановкой."},
		{"Квадратные уравнения", "Найдите корни через дискриминант: № 1–10."},
		{"Системы уравнений", "Решите три системы способом подстановки и сложения."},
		{"Функции и графики", "Постройте графики y = 2x − 3 и y = x² и найдите точки пересечения."},
		{"Неравенства", "Решите неравенства и изобразите решение на числовой прямой."},
		{"Геометрия: площади", "Найдите площади фигур в задачах № 5–14."},
		{"Текстовые задачи", "Составьте уравнение и решите 6 задач на движение и работу."},
	},
	"english": {
		{"Present Simple", "Write 8 sentences about your daily routine in Present Simple."},
		{"Past Simple", "Write 10 sentences in Past Simple about your weekend."},
		{"Present Perfect", "Make a list of 6 things you have already done this week."},
		{"Modal verbs", "Complete the dialogue using can, must, should."},
		{"Conditionals", "Write 5 sentences with the first and second conditional."},
		{"Phrasal verbs", "Use 8 phrasal verbs from the list in your own sentences."},
		{"Reading practice", "Read the text and answer 6 comprehension questions."},
		{"Speaking: my city", "Record a one-minute talk about Dushanbe, Khujand or your city."},
	},
	"robotics": {
		{"Знакомство с Arduino", "Подключите светодиод и заставьте его мигать раз в секунду."},
		{"Кнопка и светодиод", "Включайте светодиод по нажатию кнопки."},
		{"Датчик расстояния", "Выведите расстояние до препятствия в монитор порта."},
		{"Серводвигатель", "Поворачивайте сервопривод на 0, 90 и 180 градусов."},
		{"Моторы и колёса", "Запрограммируйте движение вперёд-назад на 3 секунды."},
		{"Робот объезжает препятствие", "Добавьте поворот при расстоянии менее 20 см."},
		{"Линия и датчики света", "Настройте движение вдоль чёрной линии."},
		{"Проект: робот-уборщик", "Соберите схему и опишите алгоритм робота-уборщика."},
	},
}

// mreward — награда витрины mobile/ с картинкой по категории.
type mreward struct {
	name, desc, category, image string
	price, stock                int
}

var mobileRewards = []mreward{
	{"Фирменный блокнот «Линия»", "Твёрдая обложка, 120 страниц в точку для конспектов.", "Мерч", "reward_merch.png", 80, 9},
	{"Скидка 25 с. на оплату месяца", "Применяется на следующий счёт центра.", "Скидки", "reward_discount.png", 150, 15},
	{"Разбор проекта 1-на-1 с ментором", "30 минут персонального code review после урока.", "Привилегии", "reward_privilege.png", 120, 4},
	{"Худи «Сино Академия»", "Лимитированная коллекция с логотипом центра.", "Мерч", "reward_merch.png", 450, 2},
}

// rewardCategoryImage — картинка для прежних наград центра 1 по категории.
var rewardCategoryImage = map[string]string{
	"Мерч": "reward_merch.png", "Скидки": "reward_discount.png", "Канцелярия": "reward_merch.png", "Опыт": "reward_privilege.png",
}

// Имена людей — как SeedPeople в mobile/.
var (
	mobileMale   = []string{"Алишер", "Рустам", "Фаррух", "Сиёвуш", "Бехруз", "Дониёр", "Саид", "Умеджон", "Фирдавс", "Далер", "Мухаммад", "Амир", "Шахзод", "Артём", "Никита", "Егор", "Максим", "Илья", "Рамазон", "Сорбон"}
	mobileFemale = []string{"Мадина", "Зарина", "Нигина", "Самина", "Дилноза", "Парвина", "Ситора", "Мехрангез", "Лайло", "Фируза", "Гулнора", "Малика", "Шахноза", "Зулфия", "Хуршеда", "Камила", "Анна", "Мария", "София", "Алина"}
	mobileLast   = []string{"Рахимов", "Саидов", "Каримов", "Назаров", "Исмоилов", "Шарипов", "Давлатов", "Холиков", "Бобоев", "Мирзоев", "Одинаев", "Юсупов", "Курбонов", "Ходжаев", "Сафаров", "Азизов", "Раджабов", "Умаров", "Муродов", "Султонов", "Зарипов", "Ахмедов", "Кузнецов", "Соколов"}
)

// mobileChatLines — переписка преподавателя с родителями (по мотивам mock_seed_teacher_chats.dart).
var mobileChatLines = [][]demoChatMessage{
	{{fromTeacher: false, text: "Здравствуйте! Как успехи у сына на этой неделе?", minutesAgo: 3000},
		{fromTeacher: true, text: "Добрый день! Стал увереннее решать задачи, на последнем уроке получил «5».", minutesAgo: 2950},
		{fromTeacher: false, text: "Спасибо, очень рады!", minutesAgo: 2900}},
	{{fromTeacher: true, text: "Напоминаю: в пятницу проверочная работа, пусть повторит последние две темы.", minutesAgo: 1500},
		{fromTeacher: false, text: "Хорошо, проследим. Можно прислать материалы?", minutesAgo: 1440}},
	{{fromTeacher: false, text: "Дочь вчера пропустила занятие по болезни. Что нужно сделать дома?", minutesAgo: 600},
		{fromTeacher: true, text: "Выздоравливайте! Задание есть в разделе «Домашние задания», срок сдвину на неделю.", minutesAgo: 560}},
}

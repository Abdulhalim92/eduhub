// Имена людей и названия филиалов демо-данных.

package main

import "strings"

var (
	maleFirst = []string{"Рустам", "Дилшод", "Фарход", "Зафар", "Бахтиёр", "Умед", "Парвиз", "Мансур",
		"Саидали", "Фирдавс", "Далер", "Шахбоз", "Бехруз", "Фаррух", "Сухроб", "Алишер"}
	femaleFirst = []string{"Фарида", "Нигора", "Мадина", "Ситора", "Гулнора", "Лайло", "Мехрона", "Дильбар",
		"Шахзода", "Зарина", "Нилуфар", "Фарангис", "Мунира", "Сабрина", "Парвина", "Дильноза"}
	// Фамилии в мужской форме; женская образуется в femaleSurname.
	surnames = []string{"Хакимов", "Азизов", "Рахимов", "Шарипов", "Умаров", "Исмоилов", "Назаров", "Каримов",
		"Саидов", "Юсупов", "Сафаров", "Мирзоев", "Одинаев", "Раджабов", "Давлатов", "Рахмонзода"}
)

// personName — ФИО по номеру n: чётный — мужчина, нечётный — женщина, фамилия согласована по роду.
// Разные n с разным остатком от деления на 512 дают разные ФИО, поэтому внутри центра достаточно
// не пересекающихся диапазонов номеров.
func personName(n int) string {
	if n < 0 {
		n = -n
	}
	k := (n / 2) % 256
	a, b := k%16, k/16
	last := surnames[(b+5*a)%len(surnames)]
	if n%2 == 0 {
		return maleFirst[a] + " " + last
	}
	return femaleFirst[a] + " " + femaleSurname(last)
}

// femaleSurname — женская форма фамилии: -ов/-ев → -ова/-ева; -зода и прочие не меняются.
func femaleSurname(last string) string {
	if strings.HasSuffix(last, "ов") || strings.HasSuffix(last, "ев") {
		return last + "а"
	}
	return last
}

// parentName — мать ученика с его фамилией в женской форме.
func parentName(child string) string {
	parts := strings.Fields(child)
	if len(parts) < 2 {
		return "Мавзуна Рахимова"
	}
	last := parts[len(parts)-1]
	if strings.HasSuffix(last, "ова") || strings.HasSuffix(last, "ева") {
		return "Мавзуна " + last
	}
	return "Мавзуна " + femaleSurname(last)
}

// staffFullName — ФИО сотрудника центра; номера сотрудников центра: centerID*40 + i.
func staffFullName(centerID int64, i int) string { return personName(int(centerID)*40 + i) }

// studentName — ФИО ученика центра; диапазон номеров не пересекается с сотрудниками.
func studentName(centerID int64, i int) string { return personName(int(centerID)*40 + 100 + i) }

// localBranch — филиал по району города центра (для центров без заявки на модерацию).
func localBranch(centerID int64, city string) string {
	districts := map[string][]string{
		"Душанбе": {"Исмоили Сомони", "Шохмансур", "Фирдавси", "Сино"},
		"Худжанд": {"Панчшанбе", "Пахтакор"},
	}
	if d, ok := districts[city]; ok {
		return "Филиал «" + d[int(centerID)%len(d)] + "»"
	}
	if city == "" {
		return "Филиал «Центральный»"
	}
	return "Филиал «" + city + "»"
}

// groupTitles — названия групп по направлению центра: название группы и курс.
func groupTitles(direction string) [][2]string {
	switch direction {
	case "Математика":
		return [][2]string{{"Математика 5 класс · утро", "Математика"}, {"Алгебра 8 класс · вечер", "Математика"}}
	case "Английский язык":
		return [][2]string{{"Английский A1 · утро", "Английский язык"}, {"Английский B1 · вечер", "Английский язык"}}
	case "Программирование":
		return [][2]string{{"Python для школьников", "Программирование"}, {"Веб-разработка · старт", "Программирование"}}
	case "Робототехника":
		return [][2]string{{"Робототехника LEGO · младшие", "Робототехника"}, {"Arduino · старшие", "Робототехника"}}
	case "Подготовка к НЦТ":
		return [][2]string{{"НЦТ · математика", "Подготовка к НЦТ"}, {"НЦТ · химия и биология", "Подготовка к НЦТ"}}
	case "Творчество":
		return [][2]string{{"Рисование · младшие", "Творчество"}, {"Дизайн и иллюстрация", "Творчество"}}
	case "Шахматы":
		return [][2]string{{"Шахматы · начинающие", "Шахматы"}, {"Шахматы · турнирная группа", "Шахматы"}}
	case "Музыка":
		return [][2]string{{"Фортепиано · начальный", "Музыка"}, {"Гитара · начальный", "Музыка"}}
	}
	return [][2]string{{"Общая группа · утро", direction}, {"Общая группа · вечер", direction}}
}

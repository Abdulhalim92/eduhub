package main

import "time"

// demoChat — диалог демо-преподавателя с собеседником: сообщения со сдвигом от текущего момента.
type demoChat struct {
	peerPhone string
	messages  []demoChatMessage
}

type demoChatMessage struct {
	fromTeacher bool
	minutesAgo  int
	text        string
}

// demoChats — переписка демо-преподавателя (LRN-CHT-010) по мотивам моков мобильного приложения.
var demoChats = []demoChat{
	{peerPhone: demoParentPhone, messages: []demoChatMessage{
		{true, 45, "Ваш ребёнок сегодня отсутствовал на уроке. Всё ли в порядке?"},
		{false, 21, "Добрый вечер! Приболел, справку принесём в четверг."},
		{true, 20, "Спасибо, что сообщили о пропуске"},
	}},
	{peerPhone: demoParent2Phone, messages: []demoChatMessage{
		{true, 5*24*60 + 60, "Ваша дочь отлично написала контрольную."},
		{false, 5 * 24 * 60, "Хорошо, спасибо!"},
	}},
	{peerPhone: demoStudentPhone, messages: []demoChatMessage{
		{true, 5 * 60, "Домашнее задание по теме «Flexbox» принято."},
		{false, 3 * 60, "Когда будет следующий тест?"},
	}},
}

// buildChats создаёт диалоги демо-преподавателя с родителями и учеником; последнее входящее сообщение
// остаётся непрочитанным. Идемпотентно: при существующих диалогах преподавателя ничего не делает.
func (e *demoEnv) buildChats() {
	teacher := e.accounts[demoTeacherPhone]
	if e.err != nil || teacher == 0 {
		return
	}
	if e.id(`SELECT count(*) FROM dialogs WHERE account_a = ? OR account_b = ?`, teacher, teacher) > 0 {
		return
	}
	for _, c := range demoChats {
		peer := e.id(`SELECT id FROM accounts WHERE phone = ?`, c.peerPhone)
		if peer == 0 {
			continue
		}
		did := e.id(`INSERT INTO dialogs (account_a, account_b) VALUES (?, ?) RETURNING id`, min(teacher, peer), max(teacher, peer))
		var lastTeacher int64
		for _, m := range c.messages {
			sender := peer
			if m.fromTeacher {
				sender = teacher
			}
			at := e.now.Add(-time.Duration(m.minutesAgo) * time.Minute)
			id := e.id(`INSERT INTO messages (dialog_id, sender_account_id, text, created_at) VALUES (?, ?, ?, ?) RETURNING id`, did, sender, m.text, at)
			if m.fromTeacher {
				lastTeacher = id
			}
			e.exec(`UPDATE dialogs SET last_message_at = ? WHERE id = ?`, at, did)
		}
		if lastTeacher > 0 {
			e.exec(`INSERT INTO dialog_reads (dialog_id, account_id, last_read_message_id) VALUES (?, ?, ?)`, did, teacher, lastTeacher)
		}
	}
}

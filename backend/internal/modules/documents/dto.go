package documents

// Period — период справки о выплатах: даты YYYY-MM-DD включительно (Душанбе); пусто — без границы.
type Period struct {
	From string
	To   string
}

// ContractTemplateDTO — шаблон договора центра с родителем.
type ContractTemplateDTO struct {
	Text         string   `json:"text"`
	Placeholders []string `json:"placeholders"`
}

// ContractTemplateRequest — тело PUT /centers/{id}/contract-template.
type ContractTemplateRequest struct {
	Text string `json:"text"`
}

// ContractVars — значения полей шаблона договора.
type ContractVars struct {
	Child  string
	Parent string
	Group  string
	Price  string
	Date   string
}

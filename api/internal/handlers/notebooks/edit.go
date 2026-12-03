package notebooks

import (
	"encoding/json"
	"log"
	"net/http"

	"api/internal/validation"

	"github.com/gin-gonic/gin"
)

type pageEdit struct {
	SectionID string          `json:"section_id" binding:"required"`
	PageID    string          `json:"page_id" binding:"required"`
	Base      json.RawMessage `json:"base" binding:"required"`
	Content   json.RawMessage `json:"content" binding:"required"`
}

type notebookEdit struct {
	Base        json.RawMessage `json:"base,omitempty"`
	Replacement json.RawMessage `json:"replacement,omitempty"`
	Pages       []pageEdit      `json:"pages,omitempty" binding:"dive"`
}

func (h *NotebooksHandler) GetNotebookEditor(c *gin.Context) {
	c.Header("Cache-Control", "no-store")
	h.runEditorRPC(c, "edit_notebook", gin.H{"p_change": nil})
}

func (h *NotebooksHandler) SaveNotebookEditor(c *gin.Context) {
	var edit notebookEdit
	if err := c.ShouldBindJSON(&edit); err != nil || !edit.valid() {
		c.JSON(http.StatusBadRequest, gin.H{"error": "некорректные изменения тетради"})
		return
	}
	h.runEditorRPC(c, "edit_notebook", gin.H{"p_change": edit})
}

func (edit notebookEdit) valid() bool {
	if len(edit.Replacement) != 0 {
		var replacement NotebookContent
		return len(edit.Base) != 0 && len(edit.Pages) == 0 &&
			json.Unmarshal(edit.Replacement, &replacement) == nil && replacement.Sections != nil
	}
	return len(edit.Base) == 0 && len(edit.Pages) > 0
}

func (h *NotebooksHandler) SetNotebookEditor(c *gin.Context) {
	editor := c.Param("editor")
	var request struct {
		Enabled *bool `json:"enabled" binding:"required"`
	}
	if !validation.IsValidUUID(editor) || c.ShouldBindJSON(&request) != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "нужны ID профиля и флаг доступа"})
		return
	}
	h.runEditorRPC(c, "set_notebook_editor", gin.H{"p_editor": editor, "p_enabled": *request.Enabled})
}

func (h *NotebooksHandler) runEditorRPC(c *gin.Context, function string, params gin.H) {
	id := c.Param("id")
	if !validation.IsValidUUID(id) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "невалидный UUID"})
		return
	}
	ctx := c.Request.Context()
	user, err := h.getRubiumUserID(ctx, c.MustGet("user_id").(string))
	if err != nil {
		c.JSON(http.StatusForbidden, gin.H{"error": "профиль недоступен"})
		return
	}
	params["p_notebook"] = id
	params["p_user"] = user

	var result map[string]json.RawMessage
	if err := h.client.RPC(ctx, function, true, params, &result); err != nil {
		log.Printf("%s: %v", function, err)
		c.JSON(http.StatusInternalServerError, gin.H{"error": "ошибка доступа к тетради"})
		return
	}
	switch string(result["status"]) {
	case `"ok"`:
		c.JSON(http.StatusOK, result)
	case `"forbidden"`:
		c.JSON(http.StatusForbidden, gin.H{"error": "нет доступа к редактированию"})
	case `"not_found"`:
		c.JSON(http.StatusNotFound, gin.H{"error": "тетрадь не найдена"})
	case `"invalid_editor"`:
		c.JSON(http.StatusBadRequest, gin.H{"error": "укажи ID профиля другого пользователя"})
	case `"conflict"`:
		c.JSON(http.StatusConflict, gin.H{"error": "тетрадь изменилась после загрузки"})
	case `"editor_limit"`:
		c.JSON(http.StatusConflict, gin.H{"error": "В тетради уже есть соавтор. Чтобы пригласить другого, сначала отзови текущий доступ."})
	default:
		c.JSON(http.StatusInternalServerError, gin.H{"error": "неизвестный ответ при редактировании"})
	}
}

package notebooks

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"api/internal/middleware"
	"api/internal/supabase"

	"github.com/gin-gonic/gin"
)

func TestNotebookEditorHTTP(t *testing.T) {
	const notebookID = "550e8400-e29b-41d4-a716-446655440000"
	const editorID = "550e8400-e29b-41d4-a716-446655440001"
	tests := []struct {
		name, method, suffix, body, rpc, response string
		status                                    int
	}{
		{"open", "GET", "/edit", "", "edit_notebook", `{"status":"ok","can_manage":false,"content":null}`, 200},
		{"page update", "PUT", "/edit", `{"pages":[{"section_id":"s","page_id":"p","base":null,"content":"new"}]}`, "edit_notebook", `{"status":"ok"}`, 200},
		{"stale page", "PUT", "/edit", `{"pages":[{"section_id":"s","page_id":"p","base":"old","content":"new"}]}`, "edit_notebook", `{"status":"conflict"}`, 409},
		{"missing base", "PUT", "/edit", `{"pages":[{"section_id":"s","page_id":"p","content":"new"}]}`, "", "", 400},
		{"invalid replacement", "PUT", "/edit", `{"base":null,"replacement":null}`, "", "", 400},
		{"collaborator structure update", "PUT", "/edit", `{"base":null,"replacement":{"sections":[]}}`, "edit_notebook", `{"status":"forbidden"}`, 403},
		{"legacy snapshot cannot bypass conflict detection", "PUT", "", `{"content":{"sections":[]}}`, "", "", 409},
		{"revoke", "PUT", "/editors/" + editorID, `{"enabled":false}`, "set_notebook_editor", `{"status":"ok"}`, 200},
		{"second editor exceeds notebook capacity", "PUT", "/editors/" + editorID, `{"enabled":true}`, "set_notebook_editor", `{"status":"editor_limit"}`, 409},
		{"external user", "GET", "/edit", "", "edit_notebook", `{"status":"forbidden"}`, 403},
		{"unauthenticated", "GET", "/edit", "", "", "", 401},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			rpcCalled := make(chan struct{}, 1)
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.Header().Set("Content-Type", "application/json")
				switch r.URL.Path {
				case "/auth/v1/user":
					w.Write([]byte(`{"id":"auth-user"}`))
				case "/rest/v1/rubium_users":
					if r.URL.Query().Get("auth_id") != "eq.auth-user" {
						t.Error("profile lookup must use the authenticated user")
					}
					w.Write([]byte(`[{"id":"profile-user"}]`))
				case "/rest/v1/notebooks":
					if r.Method != http.MethodGet || tt.suffix != "" {
						t.Errorf("unexpected legacy notebook request: %s %s", r.Method, r.URL)
					}
					w.Write([]byte(`[{"user_id":"profile-user"}]`))
				case "/rest/v1/rpc/" + tt.rpc:
					rpcCalled <- struct{}{}
					var body map[string]json.RawMessage
					if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
						t.Error(err)
					}
					if string(body["p_user"]) != `"profile-user"` || string(body["p_notebook"]) != `"`+notebookID+`"` {
						t.Errorf("unexpected RPC parameters: %s", body)
					}
					if r.Header.Get("Authorization") != "Bearer service" {
						t.Error("RPC must use the service role")
					}
					if tt.rpc == "set_notebook_editor" && (string(body["p_editor"]) != `"`+editorID+`"` || tt.body != `{"enabled":`+string(body["p_enabled"])+`}`) {
						t.Errorf("unexpected access update: %s", body)
					}
					w.Write([]byte(tt.response))
				default:
					t.Errorf("unexpected upstream request: %s", r.URL)
					http.NotFound(w, r)
				}
			}))
			defer server.Close()

			client := supabase.NewClient(server.URL, "anon", "service")
			handler := NewNotebooksHandler(client)
			router := gin.New()
			group := router.Group("/notebooks", middleware.RequireAuth(client))
			group.PUT("/:id", handler.UpdateNotebook)
			group.GET("/:id/edit", handler.GetNotebookEditor)
			group.PUT("/:id/edit", handler.SaveNotebookEditor)
			group.PUT("/:id/editors/:editor", handler.SetNotebookEditor)

			request := httptest.NewRequest(tt.method, "/notebooks/"+notebookID+tt.suffix, strings.NewReader(tt.body))
			if tt.status != 401 {
				request.Header.Set("Authorization", "Bearer token")
			}
			response := httptest.NewRecorder()
			router.ServeHTTP(response, request)
			if response.Code != tt.status {
				t.Fatalf("status = %d, want %d: %s", response.Code, tt.status, response.Body)
			}
			if (len(rpcCalled) > 0) != (tt.rpc != "") {
				t.Error("unexpected RPC call state")
			}
		})
	}
}

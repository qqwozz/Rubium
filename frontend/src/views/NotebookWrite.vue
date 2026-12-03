<template>
  <div class="notebook-write-page">
    <MobileHeader v-if="isMobile" @toggle="mobileSidebarRef?.toggle()" />

    <div class="page-body">
      <ThinSidebar v-if="!isMobile" ref="sidebarRef" />
      <Sidebar v-if="isMobile" ref="mobileSidebarRef" />

      <div class="main-content">
        <header class="topbar">
          <button class="back-btn" @click="router.push('/notebooks')">
            <i class="fas fa-arrow-left"></i> К тетрадям
          </button>
          <span class="page-title">{{ notebook?.title || 'Тетрадь' }}</span>
          <button v-if="isLoaded" class="btn-save" @click="saveNotebook" :disabled="saving">
            <i v-if="saving" class="fas fa-spinner fa-spin"></i>
            <span v-else><i class="fas fa-check"></i> Сохранить</span>
          </button>
        </header>

        <p v-if="loadError || saveError" role="alert">{{ loadError || saveError }}</p>
        <details v-if="canManage">
          <summary>Доступ к редактированию</summary>
          <p>Владелец и один соавтор могут редактировать тетрадь.</p>
          <label>
            ID профиля соавтора
            <input v-model.trim="editorId" placeholder="ID из ссылки /user/…" />
          </label>
          <button :disabled="!editorId || changingAccess" @click="changeAccess(true)">Выдать доступ</button>
          <button :disabled="!editorId || changingAccess" @click="changeAccess(false)">Отозвать доступ</button>
          <p v-if="accessMessage" role="status">{{ accessMessage }}</p>
          <label>
            Ссылка для соавтора
            <input readonly :value="editorLink" @focus="$event.target.select()" />
          </label>
        </details>

        <div v-if="isLoaded" class="editor-layout">
          <div class="sections-panel">
            <div class="sections-header">
              <span>Разделы</span>
              <button v-if="canManage" class="btn-add-section" @click="addSection" title="Добавить раздел">
                <i class="fas fa-plus"></i>
              </button>
            </div>

            <div v-if="sections.length === 0" class="sections-empty">
              <div class="empty-icon"><i class="fas fa-folder-open"></i></div>
              <p>Нет разделов</p>
            </div>

            <div v-for="(section, si) in sections" :key="section.id" class="section-item">
              <div class="section-header" :class="{ active: openSections.includes(section.id) }">
                <i 
                  class="fas fa-chevron-right section-arrow" 
                  :class="{ rotated: openSections.includes(section.id) }"
                  @click="toggleSection(section.id)"
                ></i>

                <input 
                  v-if="editingSectionId === section.id"
                  v-model="section.title"
                  class="section-title-input"
                  @blur="editingSectionId = null"
                  @keydown.enter="editingSectionId = null"
                  @keydown.esc="editingSectionId = null"
                  @input="debouncedSave"
                  ref="sectionInput"
                />
                <span 
                  v-else
                  class="section-title"
                  @click="toggleSection(section.id)"
                  @dblclick="startEditSection(section.id)"
                >{{ section.title }}</span>

                <div v-if="canManage" class="section-actions">
                  <button class="btn-icon" @click.stop="startEditSection(section.id)" title="Переименовать">
                    <i class="fas fa-pen"></i>
                  </button>
                  <button class="btn-icon danger" @click.stop="deleteSection(si)" title="Удалить">
                    <i class="fas fa-trash"></i>
                  </button>
                </div>
              </div>

              <div v-if="openSections.includes(section.id)" class="pages-list">
                <div 
                  v-for="page in section.pages" 
                  :key="page.id"
                  class="page-item"
                  :class="{ active: currentPage?.id === page.id }"
                  @click="selectPage(page)"
                >
                  <i class="fas fa-file"></i>
                  <span>{{ page.title || 'Без названия' }}</span>
                  <button v-if="canManage" class="btn-icon-mini" @click.stop="deletePage(si, page.id)" title="Удалить страницу">
                    <i class="fas fa-times"></i>
                  </button>
                </div>

                <button v-if="canManage" class="btn-add-page" @click="addPage(si)">
                  <i class="fas fa-plus"></i> Страница
                </button>
              </div>
            </div>
          </div>

          <div class="editor-panel">
            <div v-if="!currentPage && sections.length > 0" class="editor-empty">
              <div class="empty-icon"><i class="fas fa-file"></i></div>
              <p>Выбери или создай страницу</p>
              <button v-if="canManage" class="btn-create" @click="addPage(0)">
                <i class="fas fa-plus"></i> Создать страницу
              </button>
            </div>

            <div v-if="!currentPage && sections.length === 0" class="editor-empty">
              <div class="empty-icon"><i class="fas fa-book"></i></div>
              <p>{{ canManage ? 'Создай первый раздел' : 'Владелец ещё не создал разделы' }}</p>
              <button v-if="canManage" class="btn-create" @click="addSection">
                <i class="fas fa-plus"></i> Создать раздел
              </button>
            </div>

            <div v-if="currentPage" class="editor-content">
              <div class="page-header">
                <input 
                  v-model="currentPage.title" 
                  class="page-title-input" 
                  placeholder="Заголовок страницы"
                  :readonly="!canManage"
                  @input="debouncedSave"
                >
              </div>

              <NotebookEditor 
                :key="currentPage.id"
                v-model="currentPage.content" 
                :notebook-id="route.params.id"
                @update:modelValue="debouncedSave"
              />
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, watch, onMounted, nextTick, onBeforeUnmount } from 'vue'
import { useRoute, useRouter, onBeforeRouteLeave, onBeforeRouteUpdate } from 'vue-router'
import Sidebar from '../components/Sidebar.vue'
import ThinSidebar from '../components/ThinSidebar.vue'
import MobileHeader from '../components/MobileHeader.vue'
import { apiFetch } from '../api/client'
import { notebookEdit, notebookSnapshot, refreshNotebook } from '../api/notebookEdits'
import NotebookEditor from '../components/NotebookEditor.vue'

const route = useRoute()
const router = useRouter()
const sidebarRef = ref(null)
const mobileSidebarRef = ref(null)
const isMobile = ref(false)

const notebook = ref(null)
const sections = ref([])
const openSections = ref([])
const currentPage = ref(null)
const saving = ref(false)
const editingSectionId = ref(null)
const sectionInput = ref(null)
const isLoaded = ref(false)
const canManage = ref(false)
const loadError = ref('')
const saveError = ref('')
const editorId = ref('')
const accessMessage = ref('')
const changingAccess = ref(false)
const editorLink = ref('')

let autoSaveTimer = null
let savedContent = null
let pendingSave = null
let refreshTimer = null
let refreshing = false
let applyingRefresh = false
let active = false

function checkMobile() {
  isMobile.value = window.innerWidth <= 768
}

function debouncedSave() {
  if (!isLoaded.value || applyingRefresh) return
  if (autoSaveTimer) clearTimeout(autoSaveTimer)
  autoSaveTimer = setTimeout(() => {
    saveNotebook()
  }, 1500)
}

function handleKeydown(event) {
  if ((event.ctrlKey || event.metaKey) && event.key === 's') {
    event.preventDefault()
    saveNotebook()
  }
}

function preserveUnsavedDraft(event) {
  if (!isLoaded.value || !notebookEdit(savedContent, notebookSnapshot(savedContent, sections.value))) return
  event.preventDefault()
  event.returnValue = true
}

onMounted(() => {
  active = true
  checkMobile()
  window.addEventListener('resize', checkMobile)
  loadNotebook()
  window.addEventListener('keydown', handleKeydown)
  window.addEventListener('beforeunload', preserveUnsavedDraft)
  refreshTimer = setInterval(refreshFromServer, 2000)
})

onBeforeUnmount(() => {
  active = false
  window.removeEventListener('resize', checkMobile)
  window.removeEventListener('keydown', handleKeydown)
  window.removeEventListener('beforeunload', preserveUnsavedDraft)
  clearTimeout(autoSaveTimer)
  clearInterval(refreshTimer)
})

async function saveBeforeNavigation() {
  return await saveNotebook() || confirm('Изменения не сохранены. Выйти из редактора?')
}

onBeforeRouteLeave(saveBeforeNavigation)
onBeforeRouteUpdate(async (to, from) => {
  if (to.params.id !== from.params.id) return saveBeforeNavigation()
})
watch(() => route.params.id, (id) => {
  if (route.name === 'notebook-edit' && id) loadNotebook()
})

watch(() => sections.value, () => {
  debouncedSave()
}, { deep: true, flush: 'sync' })

async function loadNotebook() {
  const id = route.params.id
  isLoaded.value = false
  canManage.value = false
  loadError.value = ''
  saveError.value = ''
  accessMessage.value = ''
  editorId.value = ''
  notebook.value = null
  sections.value = []
  openSections.value = []
  currentPage.value = null
  try {
    const data = await apiFetch(`/notebooks/${id}/edit`)
    if (!active || route.params.id !== id) return
    notebook.value = data
    canManage.value = data.can_manage
    editorLink.value = window.location.href
    savedContent = data.content
    sections.value = structuredClone(data.content?.sections || [])
    if (sections.value.length > 0) {
      openSections.value = [sections.value[0].id]
      if (sections.value[0].pages?.length > 0) {
        currentPage.value = sections.value[0].pages[0]
      }
    }
    isLoaded.value = true
  } catch (e) {
    if (route.params.id === id) loadError.value = e.message
  }
}

async function refreshFromServer() {
  if (!isLoaded.value || pendingSave || refreshing) return
  const id = route.params.id
  const base = savedContent
  refreshing = true
  try {
    const data = await apiFetch(`/notebooks/${id}/edit`)
    if (!active || route.params.id !== id || !isLoaded.value || pendingSave || savedContent !== base) return
    notebook.value = data
    if (JSON.stringify(data.content) === JSON.stringify(base)) return

    const local = notebookSnapshot(base, sections.value)
    const refreshed = refreshNotebook(base, local, data.content)
    if (!refreshed) return

    const selectedId = currentPage.value?.id
    applyingRefresh = true
    try {
      savedContent = refreshed.base
      sections.value = refreshed.sections
      currentPage.value = sections.value.flatMap(section => section.pages || [])
        .find(page => page.id === selectedId) ?? null
      openSections.value = openSections.value.filter(sectionId => sections.value.some(section => section.id === sectionId))
    } finally {
      applyingRefresh = false
    }
  } catch (e) {
    if (active && route.params.id === id && (e.status === 403 || e.status === 404)) {
      saveError.value = e.message
    }
  } finally {
    refreshing = false
  }
}

function toggleSection(sectionId) {
  const index = openSections.value.indexOf(sectionId)
  if (index > -1) {
    openSections.value.splice(index, 1)
  } else {
    openSections.value.push(sectionId)
  }
}

function addSection() {
  if (!canManage.value) return
  const newSection = {
    id: `section-${crypto.randomUUID()}`,
    title: 'Новый раздел',
    pages: []
  }
  sections.value.push(newSection)
  openSections.value.push(newSection.id)
  startEditSection(newSection.id)
  debouncedSave()
}

async function startEditSection(sectionId) {
  if (!canManage.value) return
  editingSectionId.value = sectionId
  await nextTick()
  const input = sectionInput.value?.[0] || document.querySelector('.section-title-input')
  if (input) {
    input.focus()
    input.select()
  }
}

function deleteSection(index) {
  const section = sections.value[index]
  if (confirm(`Удалить раздел "${section.title}"?`)) {
    sections.value.splice(index, 1)
    if (currentPage.value && section.pages?.includes(currentPage.value)) {
      currentPage.value = null
    }
    debouncedSave()
  }
}

function deletePage(sectionIndex, pageId) {
  const section = sections.value[sectionIndex]
  const pageIndex = section.pages.findIndex(p => p.id === pageId)
  if (pageIndex > -1) {
    if (confirm(`Удалить страницу "${section.pages[pageIndex].title}"?`)) {
      section.pages.splice(pageIndex, 1)
      if (currentPage.value?.id === pageId) {
        currentPage.value = null
      }
      debouncedSave()
    }
  }
}

function addPage(sectionIndex) {
  const newPage = {
    id: `page-${crypto.randomUUID()}`,
    title: 'Новая страница',
    content: '',
    source_task_id: null
  }
  sections.value[sectionIndex].pages.push(newPage)
  currentPage.value = newPage
  debouncedSave()
}

function selectPage(page) {
  currentPage.value = page
}

async function changeAccess(enabled) {
  const id = route.params.id
  changingAccess.value = true
  try {
    await apiFetch(`/notebooks/${id}/editors/${encodeURIComponent(editorId.value)}`, {
      method: 'PUT',
      body: JSON.stringify({ enabled })
    })
    if (route.params.id === id) accessMessage.value = enabled ? 'Доступ выдан. Отправь ссылку соавтору.' : 'Доступ отозван.'
  } catch (e) {
    if (route.params.id === id) accessMessage.value = e.message
  } finally {
    changingAccess.value = false
  }
}

function saveNotebook() {
  clearTimeout(autoSaveTimer)
  if (!isLoaded.value) return Promise.resolve(true)
  if (pendingSave) return pendingSave
  pendingSave = saveChanges(route.params.id).finally(() => { pendingSave = null })
  return pendingSave
}

async function saveChanges(id) {
  saving.value = true
  try {
    while (true) {
      const snapshot = notebookSnapshot(savedContent, sections.value)
      const edit = notebookEdit(savedContent, snapshot)
      if (!edit) break
      await apiFetch(`/notebooks/${id}/edit`, {
        method: 'PUT',
        body: JSON.stringify(edit)
      })
      savedContent = snapshot
    }
    saveError.value = ''
    return true
  } catch (e) {
    saveError.value = e.status === 409
      ? 'Кто-то уже изменил эту страницу или структуру тетради. Твой текст остался в редакторе. Скопируй его и открой свежую версию в другой вкладке, чтобы перенести правки.'
      : e.message
    return false
  } finally {
    saving.value = false
  }
}
</script>

<style scoped>
.notebook-write-page {
  display: flex;
  flex-direction: column;
  min-height: 100vh;
  background: #0a0a0a;
  color: #fafafa;
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif;
}

.page-body {
  display: flex;
  flex: 1;
}

.main-content {
  margin-left: 64px;
  flex: 1;
}

.topbar {
  display: flex;
  align-items: center;
  gap: 16px;
  padding: 16px 32px;
  border-bottom: 1px solid rgba(255,255,255,0.06);
}

.back-btn {
  background: none;
  border: none;
  color: #737373;
  cursor: pointer;
  font-family: inherit;
  font-size: 0.85rem;
  display: flex;
  align-items: center;
  gap: 8px;
  transition: color 0.15s ease;
}

.back-btn:hover {
  color: #e5e5e5;
}

.page-title {
  flex: 1;
  font-size: 0.7rem;
  font-weight: 600;
  text-transform: uppercase;
  letter-spacing: 0.12em;
  color: #525252;
  text-align: center;
}

.btn-save {
  padding: 8px 16px;
  background: #ffffff;
  color: #0a0a0a;
  border: 1px solid #ffffff;
  border-radius: 10px;
  font-family: inherit;
  font-weight: 500;
  font-size: 0.85rem;
  cursor: pointer;
  transition: all 0.2s ease;
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

.btn-save:hover:not(:disabled) {
  background: #e5e5e5;
  border-color: #e5e5e5;
}

.btn-save:disabled {
  opacity: 0.4;
  cursor: not-allowed;
}

.editor-layout {
  display: flex;
  min-height: calc(100vh - 60px);
}

.sections-panel {
  width: 280px;
  border-right: 1px solid rgba(255,255,255,0.06);
  padding: 20px 16px;
  flex-shrink: 0;
  overflow-y: auto;
  background: #0a0a0a;
}

.sections-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 16px;
  font-weight: 600;
  font-size: 0.9rem;
  color: #e5e5e5;
}

.btn-add-section {
  background: rgba(255,255,255,0.04);
  border: 1px solid rgba(255,255,255,0.06);
  color: #a3a3a3;
  width: 28px;
  height: 28px;
  border-radius: 8px;
  cursor: pointer;
  transition: all 0.15s ease;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 0.8rem;
}

.btn-add-section:hover {
  background: rgba(255,255,255,0.08);
  color: #e5e5e5;
}

.sections-empty {
  color: #525252;
  font-size: 0.85rem;
  text-align: center;
  padding: 40px 20px;
}

.empty-icon {
  width: 48px;
  height: 48px;
  margin: 0 auto 12px;
  border-radius: 12px;
  background: rgba(255,255,255,0.04);
  border: 1px solid rgba(255,255,255,0.06);
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 1.2rem;
  color: #a3a3a3;
}

.section-item {
  margin-bottom: 4px;
}

.section-header {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 8px 10px;
  border-radius: 8px;
  cursor: pointer;
  font-size: 0.85rem;
  font-weight: 500;
  transition: all 0.15s ease;
  color: #737373;
}

.section-header:hover {
  background: rgba(255,255,255,0.04);
  color: #e5e5e5;
}

.section-header.active {
  background: rgba(255,255,255,0.06);
  color: #ffffff;
}

.section-arrow {
  font-size: 0.65rem;
  transition: transform 0.2s ease;
  flex-shrink: 0;
  color: #525252;
}

.section-arrow.rotated {
  transform: rotate(90deg);
}

.section-title {
  flex: 1;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.section-title-input {
  flex: 1;
  padding: 4px 8px;
  background: rgba(255,255,255,0.04);
  border: 1px solid rgba(255,255,255,0.12);
  border-radius: 6px;
  color: #ffffff;
  font-family: inherit;
  font-size: 0.85rem;
  font-weight: 500;
  outline: none;
}

.section-actions {
  display: flex;
  gap: 2px;
  opacity: 0;
  transition: opacity 0.15s ease;
}

.section-header:hover .section-actions {
  opacity: 1;
}

.btn-icon {
  background: none;
  border: none;
  color: #525252;
  cursor: pointer;
  padding: 5px;
  border-radius: 5px;
  font-size: 0.75rem;
  transition: all 0.15s ease;
}

.btn-icon:hover {
  background: rgba(255,255,255,0.04);
  color: #e5e5e5;
}

.btn-icon.danger:hover {
  color: #ef4444;
  background: rgba(239,68,68,0.06);
}

.pages-list {
  margin-left: 18px;
  margin-top: 2px;
}

.page-item {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 7px 10px;
  border-radius: 6px;
  cursor: pointer;
  font-size: 0.8rem;
  color: #737373;
  transition: all 0.15s ease;
}

.page-item:hover {
  background: rgba(255,255,255,0.04);
}

.page-item.active {
  background: rgba(255,255,255,0.06);
  color: #ffffff;
}

.page-item i {
  font-size: 0.7rem;
  color: #525252;
}

.page-item.active i {
  color: #a3a3a3;
}

.page-item span {
  flex: 1;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.btn-icon-mini {
  background: none;
  border: none;
  color: #525252;
  cursor: pointer;
  padding: 2px 4px;
  border-radius: 4px;
  font-size: 0.7rem;
  opacity: 0;
  transition: all 0.15s ease;
}

.page-item:hover .btn-icon-mini {
  opacity: 1;
}

.btn-icon-mini:hover {
  color: #ef4444;
}

.btn-add-page {
  background: none;
  border: none;
  color: #525252;
  cursor: pointer;
  font-family: inherit;
  font-size: 0.8rem;
  padding: 7px 10px;
  width: 100%;
  text-align: left;
  border-radius: 6px;
  transition: all 0.15s ease;
  display: flex;
  align-items: center;
  gap: 6px;
}

.btn-add-page:hover {
  background: rgba(255,255,255,0.04);
  color: #a3a3a3;
}

.editor-panel {
  flex: 1;
  padding: 32px 40px;
  overflow-y: auto;
  background: #0a0a0a;
}

.editor-empty {
  text-align: center;
  padding: 80px 20px;
  color: #525252;
}

.editor-empty .empty-icon {
  width: 64px;
  height: 64px;
  margin: 0 auto 16px;
}

.editor-empty p {
  font-size: 0.95rem;
  margin-bottom: 20px;
}

.btn-create {
  padding: 10px 18px;
  background: #ffffff;
  color: #0a0a0a;
  border: 1px solid #ffffff;
  border-radius: 10px;
  font-family: inherit;
  font-weight: 500;
  font-size: 0.85rem;
  cursor: pointer;
  transition: all 0.2s ease;
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

.btn-create:hover {
  background: #e5e5e5;
  border-color: #e5e5e5;
}

.page-header {
  display: flex;
  gap: 8px;
  align-items: flex-start;
  margin-bottom: 20px;
}

.page-title-input {
  flex: 1;
  padding: 12px 16px;
  background: rgba(255,255,255,0.03);
  border: 1px solid rgba(255,255,255,0.06);
  border-radius: 10px;
  color: #ffffff;
  font-size: 1.15rem;
  font-weight: 600;
  font-family: inherit;
  outline: none;
  transition: all 0.2s ease;
  letter-spacing: -0.01em;
}

.page-title-input:focus {
  border-color: rgba(255,255,255,0.15);
  background: rgba(255,255,255,0.04);
}

.page-title-input::placeholder {
  color: #525252;
}

@media (max-width: 768px) {
  .page-body {
    display: block;
  }

  .main-content {
    margin-left: 0;
  }

  .topbar {
    display: none;
  }

  .editor-layout {
    flex-direction: column;
  }

  .sections-panel {
    width: 100%;
    border-right: none;
    border-bottom: 1px solid rgba(255,255,255,0.06);
    max-height: 280px;
    padding: 16px;
  }

  .editor-panel {
    padding: 20px 16px;
  }

  .page-title-input {
    font-size: 1rem;
  }
}
</style>

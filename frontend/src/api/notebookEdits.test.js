import assert from 'node:assert/strict'
import test from 'node:test'
import { notebookEdit, notebookSnapshot, refreshNotebook } from './notebookEdits.js'

const original = {
  sections: [{ id: 's1', title: 'Section', pages: [
    { id: 'p1', title: 'One', content: '<p>first</p>', source_task_id: 'task' },
    { id: 'p2', title: 'Two', content: '' }
  ] }]
}

test('only changed text is sent and the base snapshot stays intact', () => {
  const sections = structuredClone(original.sections)
  sections[0].pages[0].content = '<p>edited</p>'
  const snapshot = notebookSnapshot(original, sections)
  sections[0].pages[0].content = '<p>still typing</p>'
  assert.deepEqual(notebookEdit(original, snapshot), {
    pages: [{ section_id: 's1', page_id: 'p1', base: '<p>first</p>', content: '<p>edited</p>' }]
  })
  assert.equal(notebookEdit(original, original), null)
})

test('renaming and creating pages use a conditional structure replacement', () => {
  const sections = structuredClone(original.sections)
  sections[0].pages[0].title = 'New title'
  sections[0].pages.push({ id: 'p3', title: 'Three', content: '' })
  const snapshot = notebookSnapshot({ ...original, extra: true }, sections)
  assert.deepEqual(notebookEdit(original, snapshot), { base: original, replacement: snapshot })
  assert.equal(snapshot.extra, true)
  assert.deepEqual(notebookEdit(null, { sections: [] }), null)
  assert.deepEqual(notebookEdit(null, original), { base: null, replacement: original })
})

test('legacy pages without a content field use the null base', () => {
  const base = { sections: [{ id: 's1', pages: [{ id: 'p1' }] }] }
  const next = structuredClone(base)
  next.sections[0].pages[0].content = 'new text'
  assert.deepEqual(notebookEdit(base, next), {
    pages: [{ section_id: 's1', page_id: 'p1', base: null, content: 'new text' }]
  })
})

test('both open editors see saved changes while preserving drafts on different pages', () => {
  const ownerDraft = structuredClone(original)
  ownerDraft.sections[0].pages[0].content = 'owner'
  const editorSaved = structuredClone(original)
  editorSaved.sections[0].pages[1].content = 'editor'

  const ownerRefresh = refreshNotebook(original, ownerDraft, editorSaved)
  assert.deepEqual(ownerRefresh.sections[0].pages.map(page => page.content), ['owner', 'editor'])
  const merged = notebookSnapshot(ownerRefresh.base, ownerRefresh.sections)
  assert.deepEqual(notebookEdit(ownerRefresh.base, merged).pages.map(page => page.page_id), ['p1'])

  const editorRefresh = refreshNotebook(editorSaved, editorSaved, merged)
  assert.deepEqual(editorRefresh.sections[0].pages.map(page => page.content), ['owner', 'editor'])
  assert.equal(notebookEdit(editorRefresh.base, notebookSnapshot(editorRefresh.base, editorRefresh.sections)), null)
  editorRefresh.sections[0].pages[0].content = 'coauthor reply'
  assert.deepEqual(notebookEdit(editorRefresh.base, notebookSnapshot(editorRefresh.base, editorRefresh.sections)), {
    pages: [{ section_id: 's1', page_id: 'p1', base: 'owner', content: 'coauthor reply' }]
  })
})

test('same-page changes and deletions never replace a local draft', () => {
  const local = structuredClone(original)
  const remote = structuredClone(original)
  local.sections[0].pages[0].content = 'local draft'
  remote.sections[0].pages[0].content = 'other author'
  assert.equal(refreshNotebook(original, local, remote), null)
  remote.sections[0].pages.shift()
  assert.equal(refreshNotebook(original, local, remote), null)
  assert.equal(local.sections[0].pages[0].content, 'local draft')
})

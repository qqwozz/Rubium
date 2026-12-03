// Build a snapshot while dropping Vue proxies and keeping fields outside sections.
export function notebookSnapshot(base, sections) {
  return JSON.parse(JSON.stringify({ ...base, sections }))
}

function withoutPageText(notebook) {
  return {
    ...notebook,
    sections: (notebook?.sections || []).map(section => ({
      ...section,
      pages: (section.pages || []).map(({ content, ...page }) => page)
    }))
  }
}

export function notebookEdit(base, next) {
  if (JSON.stringify(withoutPageText(base)) !== JSON.stringify(withoutPageText(next))) {
    return { base, replacement: next }
  }
  const pages = []
  next.sections.forEach((section, sectionIndex) => {
    section.pages?.forEach((page, pageIndex) => {
      const previous = base.sections[sectionIndex].pages[pageIndex].content ?? null
      const content = page.content ?? null
      if (JSON.stringify(previous) !== JSON.stringify(content)) {
        pages.push({ section_id: section.id, page_id: page.id, base: previous, content })
      }
    })
  })
  return pages.length ? { pages } : null
}

export function refreshNotebook(base, local, remote) {
  const draft = notebookEdit(base, local)
  if (draft && !draft.pages) return null

  const sections = structuredClone(remote?.sections || [])
  for (const edit of draft?.pages || []) {
    const section = sections.find(item => item.id === edit.section_id)
    const page = section?.pages?.find(item => item.id === edit.page_id)
    if (!page) return null
    const current = JSON.stringify(page.content ?? null)
    if (current !== JSON.stringify(edit.base) && current !== JSON.stringify(edit.content)) return null
    page.content = edit.content
  }
  return { base: remote, sections }
}

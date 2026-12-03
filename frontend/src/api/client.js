import { supabase } from './supabase'

const API_BASE = '/api/v1'

export async function apiFetch(endpoint, options = {}) {
  const { data: { session } } = await supabase.auth.getSession()
  const token = session?.access_token

  const headers = {
    'Content-Type': 'application/json',
    ...options.headers
  }

  if (token) {
    headers['Authorization'] = `Bearer ${token}`
  }

  const response = await fetch(`${API_BASE}${endpoint}`, {
    ...options,
    headers
  })

  if (!response.ok) {
    const error = await response.json().catch(() => ({ error: 'Ошибка запроса' }))
    throw Object.assign(new Error(error.error || 'Ошибка запроса'), { status: response.status })
  }

  return response.json()
}

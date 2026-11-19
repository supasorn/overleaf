/**
 * Extra per-key bibliography details (author, title, year) used to make the
 * \cite{} autocomplete searchable by title and author, not just by key.
 * Filled by ReferencesProvider after each (re)index; read by the cite
 * completion builder.
 */
import type { Bib2JsonEntry } from './types'

export type ReferenceDetail = {
  author: string
  title: string
  year: string
}

export const referenceDetails = new Map<string, ReferenceDetail>()

// Strip LaTeX markup so "{\'E}cole {D}iffusion" matches "ecole diffusion".
export function cleanBibText(text: string | undefined): string {
  if (!text) {
    return ''
  }
  return text
    .replace(/\\[a-zA-Z]+\s*/g, '') // \emph, \textbf, ...
    .replace(/\\./g, '') // accents like \' \" \~
    .replace(/[{}$]/g, '')
    .replace(/\s+/g, ' ')
    .trim()
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
}

export function setReferenceDetails(entries: Bib2JsonEntry[]) {
  referenceDetails.clear()
  for (const entry of entries) {
    const f = entry.Fields ?? ({} as Bib2JsonEntry['Fields'])
    referenceDetails.set(entry.EntryKey, {
      author: cleanBibText(f.author),
      title: cleanBibText(f.title),
      year: cleanBibText(f.year || f.date),
    })
  }
}

// "Ho, Jonathan and Ajay Jain" -> "Ho, Jain" (every author, surnames only)
export function authorSurnames(author: string): string {
  if (!author) {
    return ''
  }
  return author
    .split(/\s+and\s+/i)
    .map(p =>
      p.includes(',') ? p.split(',')[0].trim() : p.trim().split(' ').pop() || p
    )
    .filter(Boolean)
    .join(', ')
}

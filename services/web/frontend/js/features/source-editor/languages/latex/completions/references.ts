/**
 * `cite` completions based on reference keys in the project.
 *
 * Each option is one plain line, "key · Title · Surnames Year", used both for
 * display and for fuzzy matching, so matched characters are highlighted
 * wherever they occur (key, title or author) in a single font. Only the key
 * is inserted.
 */
import { CompletionContext } from '@codemirror/autocomplete'
import { Completions } from './types'
import { metadataState } from '../../../extensions/language'
import { extendRequiredParameter } from './apply'
import { maybeGetSectionForOption } from './sections'
import {
  referenceDetails,
  authorSurnames,
} from '@/features/ide-react/references/reference-details'

export function buildReferenceCompletions(
  completions: Completions,
  context: CompletionContext
) {
  const metadata = context.state.field(metadataState, false)

  if (!metadata) {
    return
  }

  for (const referenceKey of metadata.referenceKeys) {
    const details = referenceDetails.get(referenceKey)
    let label = referenceKey
    if (details) {
      const who = [authorSurnames(details.author), details.year]
        .filter(Boolean)
        .join(' ')
      label = [referenceKey, details.title, who].filter(Boolean).join(' · ')
    }

    completions.references.push({
      type: 'reference',
      label,
      apply: referenceKey,
      extend: extendRequiredParameter,
      section: maybeGetSectionForOption(context, 'references'),
      deduplicate: {
        key: referenceKey,
        priority: 1,
      },
    })
  }
}

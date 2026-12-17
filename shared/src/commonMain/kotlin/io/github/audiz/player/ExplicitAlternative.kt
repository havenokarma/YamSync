package io.github.audiz.player

import io.github.audiz.models.FullTrackInfo
import io.github.audiz.models.TrackInfo
import kotlin.math.abs

internal fun explicitAlternative(source: FullTrackInfo, results: List<TrackInfo>): TrackInfo? {
    if (source.contentWarning.isExplicit()) return null
    if (!source.version.isAllowedSourceVersion()) return null

    val sourceId = source.id.toLongOrNull()?.takeIf { it > 0 } ?: return null
    val sourceArtistIds = source.artists.map { it.id }
    if (sourceArtistIds.isEmpty() || sourceArtistIds.any { it <= 0 }) return null
    val sourceTitle = source.title.trim()
    if (sourceTitle.isBlank()) return null
    if (source.durationMs <= 0L) return null

    return results
        .asSequence()
        .filter { candidate ->
            val candidateId = candidate.id.toLongOrNull()
            candidate.available &&
                candidateId != null && candidateId > 0 && candidateId != sourceId &&
                candidate.contentWarning.isExplicit() &&
                candidate.version.isAllowedCandidateVersion() &&
                candidate.artists.map { it.id } == sourceArtistIds &&
                candidate.title.trim().equals(sourceTitle, ignoreCase = true) &&
                candidate.durationMs > 0L &&
                abs(candidate.durationMs - source.durationMs) <= 2000L
        }
        .minByOrNull { abs(it.durationMs - source.durationMs) }
}

private fun String?.isExplicit(): Boolean =
    this?.trim()?.equals("explicit", ignoreCase = true) == true

private fun String?.isAllowedSourceVersion(): Boolean {
    val v = this?.trim().orEmpty()
    return v.isEmpty() || v.equals("clean", ignoreCase = true) || v.equals("radio edit", ignoreCase = true)
}

private fun String?.isAllowedCandidateVersion(): Boolean {
    val v = this?.trim().orEmpty()
    return v.isEmpty() || v.equals("explicit", ignoreCase = true) || v.equals("uncensored", ignoreCase = true)
}

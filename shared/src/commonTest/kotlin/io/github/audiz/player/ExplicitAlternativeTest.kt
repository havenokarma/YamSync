package io.github.audiz.player

import io.github.audiz.models.*
import kotlin.test.Test

class ExplicitAlternativeTest {
    @Test
    fun onlyMatchingRecordings() {
        val source = FullTrackInfo(id = "1", title = "Song", durationMs = 120000,
            artists = listOf(FullArtistInfo(id = 7, name = "Band")))
        val hit = TrackInfo("2", "song", 121000, listOf(TrackArtistInfo(7, "Band")),
            available = true, contentWarning = "explicit")
        val closer = hit.copy(id = "3", durationMs = 120100)
        check(explicitAlternative(source, listOf(hit, closer)) == closer)
        check(explicitAlternative(source.copy(contentWarning = "explicit"), listOf(hit)) == null)
        check(explicitAlternative(source.copy(version = "Live"), listOf(hit)) == null)
        listOf(hit.copy(id = "1"), hit.copy(version = "Remix"), hit.copy(title = "Other"),
            hit.copy(available = false), hit.copy(contentWarning = null), hit.copy(durationMs = 122001),
            hit.copy(artists = listOf(TrackArtistInfo(8, "Band")))).forEach {
            check(explicitAlternative(source, listOf(it)) == null)
        }
    }
}

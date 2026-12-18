package io.github.audiz

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.graphics.luminance
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.UIKitInteropProperties
import androidx.compose.ui.viewinterop.UIKitViewController
import io.github.audiz.player.PlayerActions
import io.github.audiz.player.PlayerUiState
import io.github.audiz.ui.CoverImageLoader
import io.github.audiz.ui.LocalMiniPlayer
import platform.UIKit.UIViewController

interface TaktMiniFactory {
    fun createHome(): UIViewController
    fun renderHome(controller: UIViewController, model: TaktHomeModel)
    fun create(): UIViewController
    fun render(controller: UIViewController, model: TaktModel)
}

class TaktModel internal constructor(state: PlayerUiState, private val actions: PlayerActions, val dark: Boolean) {
    val title = state.trackTitle
    val artist = state.artistName
    val cover = CoverImageLoader.formatCoverUrl(state.coverUri, 200).orEmpty()
    val largeCover = CoverImageLoader.formatCoverUrl(state.coverUri, 600).orEmpty()
    val hasTrack = !state.trackId.isNullOrBlank() || state.hasTrackCandidate
    val trackKey = state.trackId ?: "$artist/$title"
    val seconds = state.durationMs.coerceAtLeast(0L) / 1000.0
    val liked = state.isFavorite
    val canLike = actions.onToggleFavorite != null
    val canPrevious = actions.onPrev != null && !state.isPrevLoading
    val playing = state.isActivelyPlaying
    val fraction = state.progress.toDouble()
    val canSkip = actions.onNext != null && !state.isNextLoading
    val canToggle = !state.isPlayLoading

    fun previous() { if (canPrevious) actions.onPrev?.invoke() }
    fun like() { actions.onToggleFavorite?.invoke() }
    fun seek(value: Double) {
        if (value.isFinite() && seconds > 0) {
            actions.onSeek((value.coerceIn(0.0, 1.0) * seconds * 1000).toLong())
        }
    }
    fun expand() { actions.onExpandMobilePlayer?.invoke() }
    fun toggle() { if (canToggle) actions.onPlayPause() }
    fun next() { if (canSkip) actions.onNext?.invoke() }
}

@Composable
internal fun TaktApp(factory: TaktMiniFactory) {
    CompositionLocalProvider(LocalHome provides { links ->
        val model = TaktHomeModel(links)
        UIKitViewController(
            factory = { factory.createHome() },
            modifier = Modifier.fillMaxSize(),
            update = { factory.renderHome(it, model) },
            properties = UIKitInteropProperties(isNativeAccessibilityEnabled = true)
        )
    }, LocalMiniPlayer provides { state, actions, modifier ->
        val dark = MaterialTheme.colorScheme.background.luminance() < 0.5f
        UIKitViewController(
            factory = { factory.create() },
            modifier = modifier.fillMaxWidth().height(68.dp),
            update = { factory.render(it, TaktModel(state, actions, dark)) },
            properties = UIKitInteropProperties(isNativeAccessibilityEnabled = true)
        )
    }) { App() }
}

class TaktSong internal constructor(
    private val track: io.github.audiz.models.FullTrackInfo,
    private val vm: SearchViewModel
) {
    val key = track.id
    val title = track.title
    val artist = track.artists.joinToString { it.name }
    val cover = CoverImageLoader.formatCoverUrl(track.coverUri, 200).orEmpty()
    fun play() { vm.playHomeFreshTrack(track) }
}

class TaktHomeModel internal constructor(private val links: HomeLinks) {
    val player = TaktModel(links.player, links.actions, links.dark)
    val dark = links.dark
    private val vm = links.vm
    val playing = vm.isWaveMode && vm.playerIsPlaying && !vm.playerIsPaused
    val songs = vm.homeFreshTracks.distinctBy { it.id }.map { TaktSong(it, vm) }
    fun settings() { links.settings() }
    fun classic() { links.classic() }
    fun library() { links.library() }
    fun wave() { vm.togglePlayPauseWave() }
    fun likes() { vm.loadLikesPlaylist() }
    fun history() { vm.loadHistory() }
    fun downloads() { vm.loadDownloadedTracksPlaylist() }
    fun search(query: String) {
        if (query.isBlank()) return
        vm.searchQuery = query.trim()
        vm.performSearch()
    }
}

package io.github.audiz

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.graphics.luminance
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.UIKitInteropProperties
import androidx.compose.ui.viewinterop.UIKitViewController
import io.github.audiz.player.PlayerActions
import io.github.audiz.player.PlayerUiState
import io.github.audiz.ui.CoverImageLoader
import io.github.audiz.ui.LocalMiniPlayer
import platform.UIKit.UIViewController
import io.github.audiz.models.FullTrackInfo
import io.github.audiz.player.PlaybackQueueManager

interface TaktMiniFactory {
    fun createCollection(): UIViewController
    fun renderCollection(controller: UIViewController, model: TaktCollectionModel)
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
    CompositionLocalProvider(LocalCollection provides { links ->
        // Observe list changes independently of the player's progress updates.
        val latest = rememberUpdatedState(links)
        val model = remember(links.vm, links.tracks, links.wave, links.dark) {
            val stable = CollectionLinks(links.vm, links.dark, links.tracks, links.wave,
                { latest.value.back() }, { latest.value.advanced() }, { latest.value.add(it) })
            derivedStateOf {
                stable.vm.likesRevision
                TaktCollectionModel(stable)
            }
        }.value
        UIKitViewController(
            factory = { factory.createCollection() },
            modifier = Modifier.fillMaxSize(),
            update = { factory.renderCollection(it, model) },
            properties = UIKitInteropProperties(isNativeAccessibilityEnabled = true)
        )
    }, LocalHome provides { links ->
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

class TaktEntry internal constructor(
    val key: String, val title: String, val subtitle: String,
    val cover: String = "", val active: Boolean = false,
    private val track: FullTrackInfo? = null,
    private val links: CollectionLinks,
    private val select: () -> Unit
) {
    val isSong = track != null
    val liked = track?.let { links.vm.isTrackLiked(it) } == true
    fun favorite() { track?.let { links.vm.toggleLikeTrack(it) } }
    fun openItem() = select()
    fun enqueue() { track?.let { links.vm.addToUpNext(it) } }
    fun add() { track?.let { links.add(it) } }
    fun download() { track?.let { links.vm.downloadTrack(it.id, it.title, subtitle) } }
}

class TaktCollectionModel internal constructor(private val links: CollectionLinks) {
    private val vm = links.vm
    val dark = links.dark
    val loading = if (links.tracks && links.wave) vm.isWaveLoading else vm.isLoading
    val more = links.tracks && !links.wave && vm.canLoadMore && !vm.isLoadingAllPages
    val title = if (links.tracks) vm.currentScreenTitle else vm.searchQuery.ifBlank { "Поиск" }
    private val current = vm.playerTrackId
    private fun song(index: Int, track: FullTrackInfo): TaktEntry {
        val artist = track.artists.joinToString { it.name }
        val active = PlaybackQueueManager.isSameTrack(track, current)
        return TaktEntry("song:$index:${track.id}", track.title, artist,
            CoverImageLoader.formatCoverUrl(track.coverUri, 200).orEmpty(), active, track, links) {
            when {
                PlaybackQueueManager.isSameTrack(track, vm.playerTrackId) &&
                    (vm.playerIsPlaying || vm.playerIsPaused) -> vm.togglePlayPause()
                links.tracks -> vm.playTrackFromDisplayedList(track.id, track.title, artist)
                else -> vm.playTrack(track.id, track.title, artist)
            }
        }
    }
    val rows: List<TaktEntry> = if (links.tracks) vm.displayedTracks.mapIndexed(::song)
        else vm.searchResult?.items.orEmpty().mapIndexedNotNull { i, item ->
            val key = "${item.type}:$i"
            when (item.type) {
                "track" -> item.track?.let { song(i, it.toFullTrackInfo().copy(albums = it.albums)) }
                "artist" -> item.artist?.let { a ->
                    TaktEntry(key, a.name, "Исполнитель", links = links) { vm.loadArtistTracks(a.id, a.name) }
                }
                "album" -> item.album?.let { a ->
                    TaktEntry(key, a.title, "Альбом", links = links) { vm.loadAlbumTracks(a.id, a.title) }
                }
                "playlist" -> item.playlist?.let { p ->
                    TaktEntry(key, p.title, "Плейлист · ${p.trackCount}",
                        CoverImageLoader.formatCoverUrl(p.coverUri, 200).orEmpty(), links = links) { vm.loadPlaylist(p) }
                }
                "wave" -> item.wave?.let { w ->
                    TaktEntry(key, w.title.orEmpty().ifBlank { "Моя волна" }, w.subTitle ?: "Волна", links = links) { vm.startThematicWave(w.title, w.seeds) }
                }
                else -> null
            }
        }
    fun back() = links.back()
    fun advanced() = links.advanced()
    fun nextPage() { if (more && !vm.isLoading && vm.canLoadMore) vm.loadNextPage() }
}

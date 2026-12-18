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
import io.github.audiz.ui.LocalSettingsMenu
import io.github.audiz.ui.SettingsState
import io.github.audiz.ui.SettingsActions
import io.github.audiz.ui.AppAccentColor
import androidx.compose.ui.graphics.toArgb
import platform.UIKit.UIViewController
import io.github.audiz.models.FullTrackInfo
import io.github.audiz.models.isLocal
import io.github.audiz.search.SearchSource
import io.github.audiz.tracklist.TrackListSortField
import io.github.audiz.player.PlaybackQueueManager

interface TaktMiniFactory {
    fun createPreferences(): UIViewController
    fun renderPreferences(controller: UIViewController, model: TaktPreferencesModel)
    fun createCollection(): UIViewController
    fun renderCollection(controller: UIViewController, model: TaktCollectionModel)
    fun createHome(): UIViewController
    fun renderHome(controller: UIViewController, model: TaktHomeModel)
    fun create(): UIViewController
    fun render(controller: UIViewController, model: TaktModel)
}

class TaktModel internal constructor(state: PlayerUiState, private val actions: PlayerActions, val dark: Boolean, val tintCode: Int) {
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
    val shuffled = state.isShuffle
    val volume = state.volume.toDouble()
    val saved = state.isSavedToDisk || state.isLocalTrack
    val canSave = state.canSaveTrack || saved
    val artists = state.trackArtists.map { a -> TaktArtist(a.name) { actions.onOpenArtist?.invoke(a) } }
    fun setVolume(value: Double) { actions.onVolumeChange(value.coerceIn(0.0, 1.0).toFloat()) }
    fun shuffle() { actions.onToggleShuffle?.invoke() }
    fun lyrics() { actions.onOpenLyrics?.invoke() }
    fun info() { actions.onOpenTrackInfo?.invoke() }
    fun queue() { actions.onOpenQueue?.invoke() }
    fun equalizer() { actions.onOpenEqualizer?.invoke() }
    fun save() { actions.onSaveOrManageTrack?.invoke() }
    fun share() { actions.onShareTrack?.invoke() }
    fun add() { actions.onAddToPlaylist?.invoke() }
    fun manage() { actions.onManageTrackRemoval?.invoke() }
    fun themes() { actions.onOpenWaveThemes?.invoke() }
    fun resetWave() { actions.onResetWave?.invoke() }
    fun toggle() { if (canToggle) actions.onPlayPause() }
    fun next() { if (canSkip) actions.onNext?.invoke() }
}

@Composable
internal fun TaktApp(factory: TaktMiniFactory) {
    CompositionLocalProvider(LocalSettingsMenu provides { state, actions, open ->
        val colors = MaterialTheme.colorScheme
        val preferences = TaktPreferencesModel(state, actions, open,
            colors.background.luminance() < 0.5f, colors.primary.toArgb())
        UIKitViewController(
            factory = { factory.createPreferences() },
            modifier = Modifier.fillMaxSize(),
            update = { factory.renderPreferences(it, preferences) },
            properties = UIKitInteropProperties(isNativeAccessibilityEnabled = true)
        )
    }, LocalCollection provides { links ->
        // Observe list changes independently of the player's progress updates.
        val tint = MaterialTheme.colorScheme.primary.toArgb()
        val latest = rememberUpdatedState(links)
        val model = remember(links.vm, links.tracks, links.wave, links.dark, tint) {
            val stable = CollectionLinks(links.vm, links.dark, links.tracks, links.wave,
                { latest.value.back() }, { latest.value.remove(it) }, { latest.value.deletePlaylist() }, { latest.value.add(it) })
            derivedStateOf {
                stable.vm.likesRevision
                TaktCollectionModel(stable, tint)
            }
        }.value
        UIKitViewController(
            factory = { factory.createCollection() },
            modifier = Modifier.fillMaxSize(),
            update = { factory.renderCollection(it, model) },
            properties = UIKitInteropProperties(isNativeAccessibilityEnabled = true)
        )
    }, LocalHome provides { links ->
        val shelves = remember(links.vm) { derivedStateOf { buildShelves(links.vm) } }
        val model = TaktHomeModel(links, shelves.value, MaterialTheme.colorScheme.primary.toArgb())
        UIKitViewController(
            factory = { factory.createHome() },
            modifier = Modifier.fillMaxSize(),
            update = { factory.renderHome(it, model) },
            properties = UIKitInteropProperties(isNativeAccessibilityEnabled = true)
        )
    }, LocalMiniPlayer provides { state, actions, modifier ->
        val tint = MaterialTheme.colorScheme.primary.toArgb()
        val dark = MaterialTheme.colorScheme.background.luminance() < 0.5f
        UIKitViewController(
            factory = { factory.create() },
            modifier = modifier.fillMaxWidth().height(68.dp),
            update = { factory.render(it, TaktModel(state, actions, dark, tint)) },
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

class TaktHomeModel internal constructor(private val links: HomeLinks, val shelves: List<TaktShelf>, tint: Int) {
    val player = TaktModel(links.player, links.actions, links.dark, tint)
    val dark = links.dark
    private val vm = links.vm
    val playing = vm.isWaveMode && vm.playerIsPlaying && !vm.playerIsPaused
    val songs = vm.homeFreshTracks.distinctBy { it.id }.map { TaktSong(it, vm) }
    fun settings() { links.settings() }
    fun devices() { links.devices() }
    val busy = vm.isPersonalPlaylistsLoading || vm.isEditorialShowcaseLoading
    fun reload() {
        if (!vm.isPersonalPlaylistsLoading && vm.currentAccessToken.isNotBlank()) vm.loadPersonalPlaylists()
        if (!vm.isEditorialShowcaseLoading) vm.loadEditorialShowcase(forceRefresh = true)
    }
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
    val local = track?.isLocal == true
    val artists = track?.artists.orEmpty().filter { it.id > 0L }.map { artist ->
        TaktArtist(artist.name,
            { links.vm.startArtistWave(artist.id.toString(), artist.name) },
            { links.vm.loadArtistTracks(artist.id.toString(), artist.name) })
    }
    fun manage() { track?.let { links.remove(it) } }
    fun openItem() = select()
    fun enqueue() { track?.let { links.vm.addToUpNext(it) } }
    fun add() { track?.let { links.add(it) } }
    fun download() { track?.let { links.vm.downloadTrack(it.id, it.title, subtitle) } }
}

class TaktCollectionModel internal constructor(private val links: CollectionLinks, val tintCode: Int) {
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
    val search = !links.tracks
    val sortable = links.tracks && !links.wave
    val sortLabel = vm.currentTrackListSort.label()
    val canDownload = sortable && !vm.isDownloadedTracksScreen
    val canRefresh = sortable && vm.isDownloadedTracksScreen
    val canDelete = canRefresh && vm.localPlaylists.any { it.title == title }
    val downloadLabel = vm.activePlaylistDownloadProgress?.let { progress ->
        val count = if (progress.totalCount > 0) " · ${progress.downloadedCount}/${progress.totalCount}" else ""
        "Скачивание$count · ${progress.playlistTitle}"
    }.orEmpty()
    val downloading = downloadLabel.isNotEmpty()
    val sourceName = vm.searchSource.name
    val youtube = vm.isYouTubeEnabled
    val soundCloud = vm.isSoundCloudEnabled
    private val request = vm.queueScrollRequest?.takeIf { links.tracks }
    val target = request?.let { r ->
        val i = vm.displayedTracks.indexOfFirst { PlaybackQueueManager.isSameTrack(it, r.trackId) }
        rows.getOrNull(i)?.key
    }.orEmpty()
    fun scrolled() { request?.let { vm.consumeQueueScrollRequest(it) } }
    fun sort(field: String) { if (sortable) vm.selectTrackListSort(TrackListSortField.valueOf(field)) }
    fun source(name: String) { if (search) vm.selectSearchSource(SearchSource.valueOf(name)) }
    fun loadAll() { if (more) vm.loadAllRemainingPages() }
    fun cancelDownload() { vm.cancelPlaylistDownload() }
    fun downloadAll() { if (canDownload) vm.downloadCurrentTrackListToLocal() }
    fun downloadSelection(keys: List<String>) {
        val selected = keys.toSet()
        val tracks = vm.displayedTracks.filterIndexed { i, t -> "song:$i:${t.id}" in selected }
        if (canDownload && tracks.isNotEmpty()) vm.downloadSelectedTracksToLocal(tracks)
    }
    fun deletePlaylist() { if (canDelete) links.deletePlaylist() }
    fun refresh() {
        if (!canRefresh) return
        val playlist = vm.localPlaylists.firstOrNull { it.title == title }
        val path = vm.activeQueueFolderPath
        when {
            playlist != null -> vm.openLocalPlaylist(playlist)
            path != null -> vm.openFolderPlaylist(folderPath = path,
                folderName = vm.activeQueueFolderName ?: title, source = vm.activeQueueSource,
                origin = vm.tracksListOrigin, isRecursive = vm.playbackSessionManager.currentSession?.isRecursive ?: true)
            else -> vm.loadDownloadedTracksPlaylist()
        }
    }
    fun nextPage() { if (more && !vm.isLoading && vm.canLoadMore) vm.loadNextPage() }
}

class TaktArtist internal constructor(
    val name: String, private val radio: () -> Unit = {}, private val show: () -> Unit
) {
    fun browse() = show()
    fun wave() = radio()
}

class TaktCard internal constructor(
    val key: String, val title: String, val subtitle: String, uri: String?,
    private val select: () -> Unit
) {
    val cover = CoverImageLoader.formatCoverUrl(uri, 400).orEmpty()
    fun playOrOpen() = select()
}

class TaktShelf internal constructor(val key: String, val title: String, val cards: List<TaktCard>)

private fun buildShelves(vm: SearchViewModel): List<TaktShelf> = listOf(
    TaktShelf("personal", "Для вас", vm.personalPlaylists.mapNotNull { item ->
        val p = item.playlist?.takeIf { it.canOpen } ?: return@mapNotNull null
        TaktCard(p.stableKey.toString(), item.displayTitle, item.description.orEmpty(), p.cover?.uri) {
            if (p.playlistUuid.isNotBlank()) vm.loadPlaylistByUuid(p.playlistUuid, item.displayTitle)
            else vm.loadPlaylistTracks(p.uid, p.kind, item.displayTitle)
        }
    }.distinctBy { it.key }),
    TaktShelf("charts", "Чарты", vm.editorialCharts.mapIndexed { i, chart ->
        TaktCard("chart:$i", chart.title, chart.description.orEmpty(), chart.coverUri) { vm.loadChart(chart) }
    }),
    TaktShelf("editorial", "Плейлисты", vm.editorialPlaylists.mapIndexed { i, p ->
        TaktCard("playlist:$i", p.title, p.description.orEmpty(), p.coverUri) { vm.loadPlaylist(p) }
    }),
    TaktShelf("new", "Новые релизы", vm.combinedNewReleases.mapIndexed { i, album ->
        TaktCard("album:$i", album.title, album.artists.joinToString(", "), album.coverUri) { vm.openNewRelease(album) }
    })
).filter { it.cards.isNotEmpty() }

class TaktSwatch internal constructor(color: AppAccentColor) {
    val key = color.key
    val title = color.title
    val rgb = color.previewColor.toArgb()
}

class TaktPreferencesModel internal constructor(
    state: SettingsState,
    private val actions: SettingsActions,
    private val route: (String) -> Unit,
    val dark: Boolean,
    val tintCode: Int
) {
    // Only pass display values to SwiftUI. Account credentials stay in the shared layer.
    val signedIn = state.currentAccessToken.isNotBlank()
    val plus = state.hasPlusSubscription == true
    val theme = state.appTheme.takeIf { it == "Dark" || it == "Light" } ?: "System"
    val swatches = AppAccentColor.entries.map { TaktSwatch(it) }
    val accentKey = AppAccentColor.fromKey(state.accentColor).key
    val normalized = state.isVolumeNormalizationEnabled
    val fadeSeconds = state.crossfadeSeconds
    val offsetDb = state.youtubeLoudnessOffsetDb.toInt()
    val historyDepth = state.waveLoopHistoryLimit
    val cloudRadio = state.waveSoundCloudEnabled
    fun offset(db: Int) = actions.onSaveYouTubeLoudnessOffsetDb(db.coerceIn(-6, 12).toFloat())
    fun historyLimit(count: Int) = actions.onSaveWaveLoopHistoryLimit(count.coerceIn(100, 1000))
    fun cloudWave(enabled: Boolean) = actions.onToggleWaveSoundCloud(enabled)
    val quality = state.selectedQuality
    val automatic = state.isRecordToDiskActive
    val listened = state.isRecordOnlyListenedActive
    val translations = state.isLyricsTranslationEnabled
    val waveGuard = state.waveLoopProtectionEnabled
    val youtube = state.isYouTubeEnabled
    val soundCloud = state.isSoundCloudEnabled
    fun close() = actions.onClose()
    fun details(key: String) = route(key)
    fun chooseTheme(key: String) = actions.onSaveTheme(key)
    fun chooseAccent(key: String) = actions.onSaveAccentColor(key)
    fun normalize(enabled: Boolean) = actions.onToggleVolumeNormalization(enabled)
    fun fade(seconds: Int) = actions.onSaveCrossfade(seconds.coerceIn(0, 12))
    fun chooseQuality(key: String) = actions.onSaveQuality(key)
    fun autoSave(enabled: Boolean) = actions.onToggleRecordToDisk(enabled)
    fun listenedOnly(enabled: Boolean) = actions.onToggleRecordOnlyListened(enabled)
    fun translate(enabled: Boolean) = actions.onToggleLyricsTranslation(enabled)
    fun protectWave(enabled: Boolean) = actions.onToggleWaveLoopProtection(enabled)
    fun enableYoutube(enabled: Boolean) = actions.onToggleYouTube(enabled)
    fun enableCloud(enabled: Boolean) = actions.onToggleSoundCloud(enabled)
    fun equalizer() { actions.onOpenEqualizer?.invoke(0) }
}

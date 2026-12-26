package com.lauraco.leafvox


import android.app.*
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import android.speech.tts.UtteranceProgressListener
import androidx.compose.runtime.*
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import java.io.File

class LeafApp : Application() {
    val player by lazy { SpeechController(this) }
}

fun offlineVoices(voices: Collection<Voice>, language: String) = voices.filter {
    !it.isNetworkConnectionRequired && it.locale.toLanguageTag().equals(language,true) &&
        TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
}.sortedByDescending { it.quality }

class SpeechController(private val app: LeafApp) {
    val store = StoreManager(app)
    private val disk = LibraryStore(File(app.filesDir,"shelf.json"))
    private val writes = Channel<Shelf>(Channel.CONFLATED)
    var error by mutableIntStateOf(0)
    var shelf by mutableStateOf(runCatching { disk.read() }.onFailure {
        error = R.string.save_error
        val f = File(app.filesDir,"shelf.json")
        if (f.exists()) f.copyTo(File(app.filesDir,"recovery-"+System.currentTimeMillis()))
    }.getOrNull() ?: LibraryStore.initial(app))
        private set
    var doc: Document
        get() = shelf.current
        private set(value) { shelf = shelf.replacing(value) }
    val duration get() = doc.length/(14f*shelf.rate)
    var playing by mutableStateOf(false)
        private set
    var ready by mutableStateOf(false)
        private set
    fun availableVoices() = if (ready) offlineVoices(tts.voices.orEmpty(),doc.lockedLanguage) else emptyList()
    var word by mutableStateOf(IntRange.EMPTY)
        private set
    var sleep by mutableIntStateOf(0)
        private set
    var milestone by mutableStateOf(false)
    private var deadline = 0L
    private val handler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob()+Dispatchers.Main.immediate)
    private var clock: Job? = null
    private var generation = 0L
    private var base = 0
    private var end = 0
    private val audio = requireNotNull(app.getSystemService(AudioManager::class.java))
    private val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
    private var resume = false
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN).setAudioAttributes(attributes)
        .setOnAudioFocusChangeListener({ change ->
            when (change) {
                AudioManager.AUDIOFOCUS_LOSS -> pause()
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT, AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK ->
                    if (playing) { pause(false); resume = true }
                AudioManager.AUDIOFOCUS_GAIN -> if (resume) { resume = false; play() }
            }
        },handler).build()
    private val tts = TextToSpeech(app) { status -> handler.post { setup(status) } }
    init {
        scope.launch(Dispatchers.IO) {
            for (snapshot in writes) {
                try { disk.save(snapshot) } catch (_: Exception) { handler.post { error = R.string.save_error } }
            }
        }
        save()
        store.connect()
    }
    private fun setup(status: Int) {
        if (status != TextToSpeech.SUCCESS) { error = R.string.voice_error; return }
        tts.setAudioAttributes(attributes)
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) = Unit
            override fun onError(id: String) {
                handler.post { if (valid(id)) { pause(); error = R.string.voice_error } }
            }
            override fun onRangeStart(id: String,start: Int,finish: Int,frame: Int) {
                handler.post {
                    if (valid(id)) {
                        word = base+start until base+finish
                        doc = doc.copy(position = doc.position.copy(charOffset = base+start))
                        save()
                    }
                }
            }
            override fun onDone(id: String) {
                handler.post {
                    if (valid(id)) {
                        val pos = doc.position
                        val range = doc.current.sentences[pos.sentenceIndex]
                        doc = doc.copy(position = pos.copy(charOffset = end,
                            sentenceIndex = pos.sentenceIndex + if (end > range.last) 1 else 0))
                        speak()
                    }
                }
            }
        })
        ready = true
    }
    fun save() { writes.trySend(shelf) }
    fun update(next: Shelf) { shelf = next; save() }
    fun open(d: Document) {
        if (doc.documentId == d.documentId) return
        pause()
        update(shelf.copy(docs = listOf(d)+shelf.docs.filterNot { it.documentId == d.documentId }, active = 0))
    }
    fun remove(d: Document) {
        if (d.sample) return
        if (doc.documentId == d.documentId) pause()
        update(shelf.copy(docs = shelf.docs - d, active = 0))
    }
    fun edit(next: Document) {
        val restart = playing
        pause()
        doc = next
        save()
        if (restart) play()
    }
    fun timer(minutes: Int) {
        sleep = minutes
        deadline = if (minutes > 0) SystemClock.elapsedRealtime()+minutes*60000L else 0
    }
    fun seek(value: Float) = edit(doc.copy(position = doc.seek(value)))
    fun skip(seconds: Int) = seek(doc.progress + seconds/duration.coerceAtLeast(1f))
    fun toggle() { if (playing) pause() else play() }
    fun pause(release: Boolean = true) {
        generation++; playing = false; word = IntRange.EMPTY
        clock?.cancel(); tts.stop()
        if (release) { audio.abandonAudioFocusRequest(focus); resume = false }
        save()
        app.stopService(Intent(app,PlaybackService::class.java))
    }
    fun play() {
        if (playing) return
        if (!ready) { error = R.string.voice_error; return }
        if (!store.pro && !doc.canPreview) doc = doc.applyFilters(Filters.Off,true)
        if (doc.progress >= 1f) doc = doc.copy(position = Position())
        val voices = availableVoices()
        val voice = voices.firstOrNull { it.name == doc.voiceName } ?: voices.firstOrNull()
        if (voice == null || tts.setVoice(voice) != TextToSpeech.SUCCESS ||
            tts.voice?.isNetworkConnectionRequired != false || tts.voice?.name != voice.name) {
            error = R.string.voice_error; return
        }
        tts.setSpeechRate(shelf.rate.coerceIn(.5f,3f))
        if (audio.requestAudioFocus(focus) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return
        playing = true
        app.startForegroundService(Intent(app,PlaybackService::class.java))
        clock = scope.launch {
            while (isActive) {
                delay(1000)
                val preview = !store.pro && doc.canPreview && doc.filterSettings != Filters.Off
                doc = doc.copy(totalListeningSeconds = doc.totalListeningSeconds+1,
                    previewSeconds = doc.previewSeconds + if (preview) 1 else 0)
                save()
                if (preview && !doc.canPreview) edit(doc.applyFilters(Filters.Off,true))
                if (deadline != 0L && SystemClock.elapsedRealtime() >= deadline) { timer(0); pause() }
            }
        }
        speak()
    }
    private fun valid(id: String) = playing && id == generation.toString()
    private fun speak() {
        while (doc.current.isSkipped || doc.position.sentenceIndex >= doc.current.sentences.size) {
            val next = doc.position.blockIndex+1
            if (next >= doc.blocks.size) {
                pause()
                if (doc.totalListeningSeconds > 0) milestone = true
                return
            }
            val boundary = doc.blocks[next].page != doc.current.page
            doc = doc.copy(position = Position(next))
            if (boundary && sleep == -1) { timer(0); pause(); return }
        }
        val range = doc.current.sentences[doc.position.sentenceIndex]
        val text = doc.current.text
        base = doc.position.charOffset.coerceIn(range.first,range.last)
        end = minOf(range.last+1,base+TextToSpeech.getMaxSpeechInputLength()-1)
        if (text[end-1].isHighSurrogate() && end > base+1) end--
        word = IntRange.EMPTY
        save()
        if (tts.speak(text.substring(base,end),TextToSpeech.QUEUE_FLUSH,null,(++generation).toString()) == TextToSpeech.ERROR) {
            pause(); error = R.string.voice_error
        }
    }
}

class PlaybackService : Service() {
    private val player get() = (application as LeafApp).player
    private lateinit var session: MediaSession
    override fun onBind(intent: Intent?) = null
    override fun onCreate() {
        super.onCreate()
        val channel = "playback"
        requireNotNull(getSystemService(NotificationManager::class.java)).createNotificationChannel(
            NotificationChannel(channel,"LeafVox",NotificationManager.IMPORTANCE_LOW))
        session = MediaSession(this,"LeafVox")
        session.setCallback(object : MediaSession.Callback() {
            override fun onPause() = player.pause()
            override fun onStop() = player.pause()
            override fun onFastForward() = player.skip(15)
            override fun onRewind() = player.skip(-15)
        })
        session.setPlaybackState(PlaybackState.Builder().setActions(PlaybackState.ACTION_PAUSE or
            PlaybackState.ACTION_STOP or PlaybackState.ACTION_FAST_FORWARD or PlaybackState.ACTION_REWIND)
            .setState(PlaybackState.STATE_PLAYING,PlaybackState.PLAYBACK_POSITION_UNKNOWN,1f).build())
        session.isActive = true
        fun control(name: String,icon: Int) = Notification.Action.Builder(
            android.graphics.drawable.Icon.createWithResource(this,icon),name,
            PendingIntent.getService(this,0,Intent(this,PlaybackService::class.java).setAction(name),PendingIntent.FLAG_IMMUTABLE)
        ).build()
        val notification = Notification.Builder(this,channel).setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(player.doc.title).setContentText("LeafVox")
            .setContentIntent(PendingIntent.getActivity(this,0,Intent(this,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE))
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(0,1,2))
            .addAction(control("-15",android.R.drawable.ic_media_rew))
            .addAction(control("Ⅱ",android.R.drawable.ic_media_pause))
            .addAction(control("+15",android.R.drawable.ic_media_ff)).setOngoing(true).build()
        startForeground(15,notification)
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            "-15" -> player.skip(-15)
            "+15" -> player.skip(15)
            "Ⅱ" -> player.pause()
        }
        if (!player.playing) stopSelf()
        return START_NOT_STICKY
    }
    override fun onDestroy() { session.release(); super.onDestroy() }
}

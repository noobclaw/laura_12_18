package com.lauraco.cueweave

import android.content.res.Configuration
import android.graphics.BitmapFactory
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.util.Locale

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ResourceTest {
    @Test fun tc07OfflineInputsPackaged() {
        val assets = RuntimeEnvironment.getApplication().assets
        listOf("demo.mp4","sample_captions_fixture.json","vosk-model-small-en-us-0.15/am/final.mdl",
            "vosk-model-small-en-us-0.15/graph/HCLr.fst").forEach { path ->
            assets.open(path).use { assertTrue(path,it.read() >= 0) }
        }
    }

    @Test @GraphicsMode(GraphicsMode.Mode.NATIVE)
    fun tc08ShareCardForEveryPreset() {
        val app = RuntimeEnvironment.getApplication()
        val cue = CaptionCue(WordLockedTimelineEngine.distribute("Keep going",0,1000))
        val track = WordLockedTimelineEngine(listOf(cue))
        val p = CaptionProject("Demo","demo.mp4",45000,60f,1080,track)
        val art = CaptionArtwork(app)
        StudioPreset.entries.forEach {
            val file = art.shareCard(app,p.copy(style=CaptionStyle(it)),cue,750)
            try {
                val info = BitmapFactory.Options().apply { inJustDecodeBounds=true }
                BitmapFactory.decodeFile(file.path,info)
                assertEquals("image/png",info.outMimeType)
                assertEquals(1080,info.outWidth)
                assertEquals(1350,info.outHeight)
            } finally { file.delete() }
        }
    }

    @Test fun tc09Locales() {
        val app = RuntimeEnvironment.getApplication()
        val expected = listOf("Projects","專案","项目","プロジェクト","프로젝트","Projekte","Projets","Proyectos","Projetos","Progetti")
        val actual = languages.map { tag ->
            val config = Configuration(app.resources.configuration).apply { setLocale(Locale.forLanguageTag(tag)) }
            app.createConfigurationContext(config).getString(R.string.projects)
        }
        assertEquals(expected,actual)
    }
}

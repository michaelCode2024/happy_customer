package com.tongyu.tongyu_agent_console
import android.content.Context
import android.media.RingtoneManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.speech.tts.TextToSpeech
import java.util.Locale

// 使用设备语音引擎；缺少中文语音时回退系统铃声。
object AlertVoice {
    private var engine:TextToSpeech?=null
    private var ready=false
    fun warmUp(context: Context) {
        if (engine == null) {
            engine = TextToSpeech(context.applicationContext) { status ->
                val localVoice = if (status == TextToSpeech.SUCCESS) engine?.voices?.firstOrNull { it.locale.language == "zh" && !it.isNetworkConnectionRequired } else null
                ready = localVoice != null && engine?.setVoice(localVoice) == TextToSpeech.SUCCESS
                engine?.setAudioAttributes(android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION).setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH).build())
            }
        }
    }
    fun play(context:Context,sender:String,test:Boolean=false,foreground:Boolean=false){
        val prefs=context.getSharedPreferences("tongyu-alerts",Context.MODE_PRIVATE)
        if(!test && context.getSystemService(android.app.NotificationManager::class.java).currentInterruptionFilter!=android.app.NotificationManager.INTERRUPTION_FILTER_ALL)return
        if(!test&&prefs.getLong("quietUntil",0)>System.currentTimeMillis())return
        if(!test&&!prefs.getBoolean("enabled",true))return
        val ringer = context.getSystemService(AudioManager::class.java).ringerMode
        if (!test && ringer == AudioManager.RINGER_MODE_SILENT) return
        if (foreground) {
            val vibrator = context.getSystemService(Vibrator::class.java)
            val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build()
            @Suppress("DEPRECATION")
            if (Build.VERSION.SDK_INT >= 26) {
                vibrator.vibrate(VibrationEffect.createOneShot(160, VibrationEffect.DEFAULT_AMPLITUDE), attrs)
            } else {
                vibrator.vibrate(160L, attrs)
            }
        }
        if (!test && ringer != AudioManager.RINGER_MODE_NORMAL) return
        fun tone(){try{RingtoneManager.getRingtone(context,RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION))?.play()}catch(_:Exception){}}
        val style=prefs.getString("style","sender")
        if(style=="tone"){tone();return}
        val name=sender.replace(Regex("[\\r\\n\\t]")," ").take(30).ifBlank{"客户"}
        val text=when(style){"sender"->"${name}给你发来了新消息";"customer"->"有客户消息，请及时查看";else->"你有新的消息来了"}
        if(engine==null){engine=TextToSpeech(context.applicationContext){status->
            val localVoice=if(status==TextToSpeech.SUCCESS)engine?.voices?.firstOrNull{it.locale.language=="zh"&&!it.isNetworkConnectionRequired}else null
            ready=localVoice!=null && engine?.setVoice(localVoice)==TextToSpeech.SUCCESS
            engine?.setAudioAttributes(android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION).setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH).build())
            if(ready)engine?.speak(text,TextToSpeech.QUEUE_FLUSH,null,"tongyu-message") else tone()
        }}else if(ready){if(engine?.speak(text,TextToSpeech.QUEUE_FLUSH,null,"tongyu-message")==TextToSpeech.ERROR)tone()}else tone()
    }
}

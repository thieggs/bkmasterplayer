package io.github.playermusica.player_musica

import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.UUID

/**
 * Tela do carro: um ESP32 com a tela da Ender 3 (firmware em
 * github.com/thieggs/tela-ender3-bkmasterplayer), ligado por Bluetooth LE.
 *
 * O celular escreve linhas de JSON em [PARA_TELA] (o estado da música) e recebe
 * as linhas da tela (comandos do knob) por notificação em [DA_TELA]. O JSON é
 * com o Dart. Conecta com autoConnect: o Android liga de novo sozinho quando a
 * tela reaparece (o carro liga), com o app tocando em segundo plano.
 */
class TelaBluetooth(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        val SERVICO: UUID = UUID.fromString("f11963f9-2711-46f1-a299-b37db28181e7")
        val PARA_TELA: UUID = UUID.fromString("ed34fc78-6c5d-405e-a812-ce3c999e41e5")
        val DA_TELA: UUID = UUID.fromString("53d448a0-173e-4aff-b788-619755f6cece")
        val CCCD: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    }

    private var events: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())
    private val adapter get() = context.getSystemService(BluetoothManager::class.java)?.adapter
    private var scanner: ScanCallback? = null

    // Daqui para baixo, só na thread principal (os callbacks do GATT passam para ela).
    private var gatt: BluetoothGatt? = null
    private var addr: String? = null
    private var paraTela: BluetoothGattCharacteristic? = null
    private var pronto = false
    private var mtu = 23
    private var ocupado = false
    private var enviando: ByteArray? = null
    private var enviado = 0

    /** Só a última importa: cada mensagem é o estado inteiro. */
    private var proxima: ByteArray? = null
    /** O arquivo de personalização: vai antes do próximo estado, sem ser trocado por ele. */
    private var arquivo: ByteArray? = null
    /** O espectro (barras do "Sem letra"): só o último, e só sem estado nem arquivo esperando. */
    private var nivel: ByteArray? = null
    private val linha = ByteArrayOutputStream()

    init {
        MethodChannel(messenger, "bkplayer/tela").setMethodCallHandler(this)
        EventChannel(messenger, "bkplayer/tela/events").setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        events = sink
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    private fun emit(m: Map<String, Any?>) {
        main.post { events?.success(m) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "scan" -> startScan()
                "stopScan" -> stopScan()
                "connect" -> connect(call.arguments as String)
                "disconnect" -> disconnect()
                "send" -> send((call.arguments as String).toByteArray(Charsets.UTF_8))
                "skin" -> {
                    arquivo = (call.arguments as String).toByteArray(Charsets.UTF_8) + '\n'.code.toByte()
                    bombeia()
                }
                "vz" -> {
                    nivel = (call.arguments as String).toByteArray(Charsets.UTF_8) + '\n'.code.toByte()
                    bombeia()
                }
                "battery" -> return result.success(battery())
                else -> return result.notImplemented()
            }
            result.success(null)
        } catch (e: Exception) { // sem permissão, Bluetooth desligado…
            result.error("tela", e.message, null)
        }
    }

    @SuppressLint("MissingPermission")
    private fun startScan() {
        val a = adapter ?: throw IllegalStateException("sem Bluetooth")
        if (!a.isEnabled) throw IllegalStateException("Bluetooth desligado")
        val s = a.bluetoothLeScanner ?: throw IllegalStateException("sem scanner BLE")
        stopScan()
        val cb = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, r: ScanResult) {
                val rec = r.scanRecord ?: return
                if (rec.serviceUuids?.any { it.uuid == SERVICO } != true) return
                emit(mapOf("e" to "found", "addr" to r.device.address, "name" to (rec.deviceName ?: "Tela BK")))
            }
        }
        scanner = cb
        // Sem filtro de hardware, como na Jam: alguns chips não casam UUID de 128 bits.
        s.startScan(null, ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(), cb)
    }

    @SuppressLint("MissingPermission")
    private fun stopScan() {
        val cb = scanner ?: return
        scanner = null
        try {
            adapter?.bluetoothLeScanner?.stopScan(cb)
        } catch (_: Exception) {
        }
    }

    @SuppressLint("MissingPermission")
    private fun connect(a: String) {
        if (a == addr && gatt != null) return
        disconnect()
        val dev = adapter?.getRemoteDevice(a) ?: throw IllegalStateException("sem Bluetooth")
        addr = a
        gatt = dev.connectGatt(context, true, callback, BluetoothDevice.TRANSPORT_LE)
    }

    @SuppressLint("MissingPermission")
    private fun disconnect() {
        val g = gatt
        gatt = null
        addr = null
        g?.disconnect()
        g?.close()
        caiu()
    }

    private fun caiu() {
        val estava = pronto
        pronto = false
        paraTela = null
        ocupado = false
        enviando = null
        proxima = null
        arquivo = null
        nivel = null
        linha.reset()
        if (estava) emit(mapOf("e" to "down"))
    }

    private fun send(dados: ByteArray) {
        proxima = dados + '\n'.code.toByte()
        bombeia()
    }

    /** Escreve o próximo pedaço: o GATT aceita uma operação por vez. */
    @SuppressLint("MissingPermission")
    private fun bombeia() {
        val g = gatt ?: return
        val c = paraTela ?: return
        if (!pronto || ocupado) return
        var m = enviando
        if (m == null || enviado >= m.size) {
            m = arquivo ?: proxima ?: nivel ?: return
            when {
                arquivo != null -> arquivo = null
                proxima != null -> proxima = null
                else -> nivel = null
            }
            enviando = m
            enviado = 0
        }
        val fim = minOf(m.size, enviado + mtu - 3)
        val pedaco = m.copyOfRange(enviado, fim)
        val ok = if (Build.VERSION.SDK_INT >= 33) {
            g.writeCharacteristic(c, pedaco, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT) == BluetoothStatusCodes.SUCCESS
        } else {
            c.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
            @Suppress("DEPRECATION")
            c.value = pedaco
            @Suppress("DEPRECATION")
            g.writeCharacteristic(c)
        }
        if (ok) {
            enviado = fim
            ocupado = true
        } else {
            main.postDelayed({ bombeia() }, 200) // pilha ocupada: tenta de novo
        }
    }

    @SuppressLint("MissingPermission")
    private fun ligaNotificacoes(g: BluetoothGatt, da: BluetoothGattCharacteristic, cccd: BluetoothGattDescriptor) {
        g.setCharacteristicNotification(da, true)
        val v = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
        if (Build.VERSION.SDK_INT >= 33) {
            g.writeDescriptor(cccd, v)
        } else {
            @Suppress("DEPRECATION")
            cccd.value = v
            @Suppress("DEPRECATION")
            g.writeDescriptor(cccd)
        }
    }

    // Junta bytes e só decodifica a linha inteira: um pedaço pode cortar um "ó" no meio.
    private fun chegou(g: BluetoothGatt, v: ByteArray) {
        main.post {
            if (g !== gatt) return@post
            for (b in v) {
                if (b != '\n'.code.toByte()) {
                    if (linha.size() < 4096) linha.write(b.toInt())
                    continue
                }
                emit(mapOf("e" to "line", "s" to linha.toString(Charsets.UTF_8.name())))
                linha.reset()
            }
        }
    }

    private fun battery(): Int =
        context.getSystemService(BatteryManager::class.java)?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY) ?: -1

    private val callback = object : BluetoothGattCallback() {
        @SuppressLint("MissingPermission")
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
            main.post {
                if (g !== gatt) return@post
                if (newState == BluetoothProfile.STATE_CONNECTED) {
                    if (!g.requestMtu(247)) g.discoverServices()
                } else {
                    caiu()
                    g.connect() // autoConnect: espera a tela aparecer de novo
                }
            }
        }

        @SuppressLint("MissingPermission")
        override fun onMtuChanged(g: BluetoothGatt, novo: Int, status: Int) {
            main.post {
                if (g !== gatt) return@post
                if (status == BluetoothGatt.GATT_SUCCESS) mtu = novo
                g.discoverServices()
            }
        }

        @SuppressLint("MissingPermission")
        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
            main.post {
                if (g !== gatt) return@post
                val s = g.getService(SERVICO)
                val para = s?.getCharacteristic(PARA_TELA)
                val da = s?.getCharacteristic(DA_TELA)
                val cccd = da?.getDescriptor(CCCD)
                if (para == null || da == null || cccd == null) { // não é a tela
                    g.disconnect()
                    return@post
                }
                paraTela = para
                ligaNotificacoes(g, da, cccd)
            }
        }

        override fun onDescriptorWrite(g: BluetoothGatt, d: BluetoothGattDescriptor, status: Int) {
            main.post {
                if (g !== gatt || paraTela == null) return@post
                pronto = true
                emit(mapOf("e" to "up"))
                bombeia()
            }
        }

        override fun onCharacteristicWrite(g: BluetoothGatt, c: BluetoothGattCharacteristic, status: Int) {
            main.post {
                if (g !== gatt) return@post
                ocupado = false
                bombeia()
            }
        }

        override fun onCharacteristicChanged(g: BluetoothGatt, c: BluetoothGattCharacteristic, value: ByteArray) =
            chegou(g, value)

        @Deprecated("Android 12 ou mais velho")
        override fun onCharacteristicChanged(g: BluetoothGatt, c: BluetoothGattCharacteristic) {
            @Suppress("DEPRECATION")
            if (Build.VERSION.SDK_INT < 33) chegou(g, c.value ?: return)
        }
    }
}

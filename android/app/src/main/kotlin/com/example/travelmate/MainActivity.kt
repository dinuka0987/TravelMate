package com.example.travelmate

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.ContactsContract.CommonDataKinds.Phone
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val pickContactRequest = 8104
    private var pendingContact: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travelmate/contacts")
            .setMethodCallHandler { call, result ->
                when {
                    call.method != "pickPhoneContact" -> result.notImplemented()
                    pendingContact != null -> result.error("busy", "Contact picker already open.", null)
                    else -> {
                        pendingContact = result
                        try {
                            startActivityForResult(
                                Intent(Intent.ACTION_PICK).setType(Phone.CONTENT_TYPE),
                                pickContactRequest
                            )
                        } catch (_: ActivityNotFoundException) {
                            pendingContact = null
                            result.error("unavailable", "No contacts app is available.", null)
                        }
                    }
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickContactRequest) return
        val result = pendingContact ?: return
        pendingContact = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val contact = contentResolver.query(
                uri, arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER, Phone.NORMALIZED_NUMBER),
                null, null, null
            )?.use { cursor ->
                if (!cursor.moveToFirst()) null else mapOf(
                    "name" to cursor.getString(0).orEmpty(),
                    "number" to (cursor.getString(2) ?: cursor.getString(1)).orEmpty()
                )
            }
            if (contact == null) result.error("unavailable", "Contact could not be read.", null)
            else result.success(contact)
        } catch (_: SecurityException) {
            result.error("unavailable", "Contact could not be read.", null)
        } catch (_: IllegalArgumentException) {
            result.error("unavailable", "Contact could not be read.", null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travelmate/contacts")
            .setMethodCallHandler(null)
        pendingContact?.success(null)
        pendingContact = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

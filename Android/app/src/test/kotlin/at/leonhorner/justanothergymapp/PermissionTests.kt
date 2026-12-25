package at.leonhorner.justanothergymapp

import android.app.Application
import android.content.pm.PackageManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** Libraries can add permissions to the app. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class PermissionTests {
    @Test
    fun theAppHasNoAccessToTheNetwork() {
        val context = RuntimeEnvironment.getApplication()

        val permissions =
            context.packageManager
                .getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
                .requestedPermissions
                .orEmpty()
                .toList()

        assertTrue(permissions.contains("android.permission.VIBRATE"))
        assertEquals(
            emptyList<String>(),
            permissions.filter { "NETWORK" in it || "INTERNET" in it },
        )
    }
}

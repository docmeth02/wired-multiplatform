/* Shows a file in Explorer or the file manager of Linux, and has their names for the kinds of files. */

#ifndef WIRED_FILE_MANAGER_H
#define WIRED_FILE_MANAGER_H

#ifdef _WIN32

#include <windows.h>
#include <shlobj.h>

/* The path has to have backslashes. */
static inline void wired_file_manager_show(const wchar_t *path) {
	PIDLIST_ABSOLUTE item = NULL;

	if(SUCCEEDED(SHParseDisplayName(path, NULL, &item, 0, NULL))) {
		SHOpenFolderAndSelectItems(item, 0, NULL, 0);
		ILFree(item);
	}
}

/* "MP3 File" for "file.mp3", whether or not there is such a file. */
static inline int wired_file_kind(const wchar_t *name, wchar_t kind[80]) {
	SHFILEINFOW info;

	if(!SHGetFileInfoW(name, FILE_ATTRIBUTE_NORMAL, &info, sizeof(info), SHGFI_USEFILEATTRIBUTES | SHGFI_TYPENAME))
		return 0;

	memcpy(kind, info.szTypeName, sizeof(info.szTypeName));
	kind[79] = 0;

	return 1;
}

#else

#include <gio/gio.h>

/* "MP3 audio" for "file.mp3", to be freed with g_free(). NULL if the kind is not known. */
static inline char *wired_file_kind(const char *name) {
	char *type = g_content_type_guess(name, NULL, 0, NULL);
	char *kind = g_content_type_is_unknown(type) ? NULL : g_content_type_get_description(type);

	g_free(type);

	return kind;
}

static inline void wired_file_manager_open(char *folder) {
	g_app_info_launch_default_for_uri_async(folder, NULL, NULL, NULL, NULL);
	g_free(folder);
}

/* Not every file manager can select a file. Then this opens its folder. */
static inline void wired_file_manager_finished(GObject *connection, GAsyncResult *result, gpointer folder) {
	GVariant *answer = g_dbus_connection_call_finish(G_DBUS_CONNECTION(connection), result, NULL);

	if(answer) {
		g_variant_unref(answer);
		g_free(folder);
	} else {
		wired_file_manager_open((char *) folder);
	}
}

static inline void wired_file_manager_show(const char *path) {
	GDBusConnection *connection = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
	GFile *file = g_file_new_for_path(path);
	GFile *folder = g_file_get_parent(file);
	char *uri = g_file_get_uri(file);
	char *folder_uri = g_file_get_uri(folder ? folder : file);
	const char *uris[] = { uri, NULL };

	if(connection) {
		g_dbus_connection_call(connection, "org.freedesktop.FileManager1", "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1",
			"ShowItems", g_variant_new("(^ass)", uris, ""), NULL, G_DBUS_CALL_FLAGS_NONE, -1, NULL, wired_file_manager_finished, folder_uri);
		g_object_unref(connection);
	} else {
		wired_file_manager_open(folder_uri);
	}

	g_free(uri);
	g_clear_object(&folder);
	g_object_unref(file);
}

/// The folder that the user has chosen for downloads. Foundation leaves the quotation marks in a path that doesn't begin with $HOME,
/// and in the sandbox of a Flatpak none does.
static inline const char *wired_downloads_folder(void) {
	return g_get_user_special_dir(G_USER_DIRECTORY_DOWNLOAD);
}

#endif

#endif

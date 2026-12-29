/* The passwords that the system keeps for the user: the Credential Manager of Windows, and the Secret Service of Linux,
   such as the GNOME keyring or KWallet. All text is UTF-8, and the caller frees what is returned. A function that fails
   sets the reason. */

#ifndef WIRED_PASSWORDS_H
#define WIRED_PASSWORDS_H

#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32

#include <windows.h>
#include <wincred.h>

static inline wchar_t *wired_passwords_wide(const char *text) {
	int length = MultiByteToWideChar(CP_UTF8, 0, text, -1, NULL, 0);
	wchar_t *wide = (wchar_t *) malloc(length * sizeof(wchar_t));

	if(wide)
		MultiByteToWideChar(CP_UTF8, 0, text, -1, wide, length);

	return wide;
}

static inline char *wired_passwords_reason(DWORD code) {
	wchar_t wide[512];
	char *text;
	DWORD length = FormatMessageW(FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS | FORMAT_MESSAGE_MAX_WIDTH_MASK, NULL, code, 0, wide, 512, NULL);
	int size = WideCharToMultiByte(CP_UTF8, 0, wide, (int) length, NULL, 0, NULL, NULL);

	text = (char *) calloc(1, size + 1);

	if(text)
		WideCharToMultiByte(CP_UTF8, 0, wide, (int) length, text, size, NULL, NULL);

	return text;
}

static inline wchar_t *wired_passwords_target(const char *service, const char *name) {
	size_t size = strlen(service) + strlen(name) + 2;
	char *text = (char *) malloc(size);
	wchar_t *wide = NULL;

	if(text) {
		strcpy_s(text, size, service);
		strcat_s(text, size, "/");
		strcat_s(text, size, name);
		wide = wired_passwords_wide(text);
		free(text);
	}

	return wide;
}

static inline char *wired_passwords_read(const char *service, const char *name, char **reason) {
	wchar_t *target = wired_passwords_target(service, name);
	CREDENTIALW *credential = NULL;
	char *secret = NULL;

	if(CredReadW(target, CRED_TYPE_GENERIC, 0, &credential)) {
		secret = (char *) calloc(1, credential->CredentialBlobSize + 1);

		if(secret)
			memcpy(secret, credential->CredentialBlob, credential->CredentialBlobSize);

		SecureZeroMemory(credential->CredentialBlob, credential->CredentialBlobSize);
		CredFree(credential);
	} else if(GetLastError() != ERROR_NOT_FOUND) {
		*reason = wired_passwords_reason(GetLastError());
	}

	free(target);

	return secret;
}

/* The label is only a comment here: the list of Windows shows the target. */
static inline bool wired_passwords_write(const char *service, const char *name, const char *label, const char *secret, char **reason) {
	CREDENTIALW credential;
	bool result;

	memset(&credential, 0, sizeof(credential));
	credential.Type = CRED_TYPE_GENERIC;
	credential.Persist = CRED_PERSIST_LOCAL_MACHINE;
	credential.TargetName = wired_passwords_target(service, name);
	credential.UserName = wired_passwords_wide(label);
	credential.CredentialBlob = (BYTE *) secret;
	credential.CredentialBlobSize = (DWORD) strlen(secret);

	/* Windows refuses a longer name. */
	if(credential.UserName && wcslen(credential.UserName) > CRED_MAX_USERNAME_LENGTH)
		credential.UserName[CRED_MAX_USERNAME_LENGTH] = 0;

	result = CredWriteW(&credential, 0);

	if(!result)
		*reason = wired_passwords_reason(GetLastError());

	free(credential.TargetName);
	free(credential.UserName);

	return result;
}

static inline bool wired_passwords_remove(const char *service, const char *name, char **reason) {
	wchar_t *target = wired_passwords_target(service, name);
	bool result = CredDeleteW(target, CRED_TYPE_GENERIC, 0) || GetLastError() == ERROR_NOT_FOUND;

	if(!result)
		*reason = wired_passwords_reason(GetLastError());

	free(target);

	return result;
}

#else

#include <libsecret/secret.h>

static inline const SecretSchema *wired_passwords_schema(void) {
	static const SecretSchema schema = {
		"com.zanka.wired.Password", SECRET_SCHEMA_NONE,
		{ { "service", SECRET_SCHEMA_ATTRIBUTE_STRING }, { "bookmark", SECRET_SCHEMA_ATTRIBUTE_STRING }, { NULL, SECRET_SCHEMA_ATTRIBUTE_STRING } },
		0, 0, 0, 0, 0, 0, 0, 0
	};

	return &schema;
}

static inline bool wired_passwords_failed(GError *error, char **reason) {
	if(!error)
		return false;

	*reason = strdup(error->message);
	g_error_free(error);

	return true;
}

/// Whether there is a password that the user did not unlock. This is no error for the library.
static inline bool wired_passwords_is_locked(const char *service, const char *name) {
	GList *items = secret_password_search_sync(wired_passwords_schema(), SECRET_SEARCH_ALL, NULL, NULL, "service", service, "bookmark", name, NULL);
	bool result = items != NULL;

	g_list_free_full(items, g_object_unref);

	return result;
}

static inline char *wired_passwords_read(const char *service, const char *name, char **reason) {
	GError *error = NULL;
	char *found = secret_password_lookup_sync(wired_passwords_schema(), NULL, &error, "service", service, "bookmark", name, NULL);
	char *secret = NULL;

	if(!wired_passwords_failed(error, reason)) {
		if(found)
			secret = strdup(found);
		else if(wired_passwords_is_locked(service, name))
			*reason = strdup("");
	}

	secret_password_free(found);

	return secret;
}

static inline bool wired_passwords_write(const char *service, const char *name, const char *label, const char *secret, char **reason) {
	GError *error = NULL;

	bool result = secret_password_store_sync(wired_passwords_schema(), SECRET_COLLECTION_DEFAULT, label, secret, NULL, &error,
		"service", service, "bookmark", name, NULL);

	return !wired_passwords_failed(error, reason) && result;
}

/// Where nothing keeps passwords there are none to remove.
static inline bool wired_passwords_has_no_store(GError *error) {
	return g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_SERVICE_UNKNOWN) || g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_NAME_HAS_NO_OWNER) ||
		g_error_matches(error, G_IO_ERROR, G_IO_ERROR_NOT_FOUND) || g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CONNECTION_REFUSED);
}

static inline bool wired_passwords_remove(const char *service, const char *name, char **reason) {
	GError *error = NULL;
	// This asks the user to unlock the keyring. Removing leaves out what is locked, without an error.
	char *secret = secret_password_lookup_sync(wired_passwords_schema(), NULL, &error, "service", service, "bookmark", name, NULL);

	if(!secret) {
		if(wired_passwords_has_no_store(error))
			g_clear_error(&error);
		else if(!error && wired_passwords_is_locked(service, name))
			*reason = strdup("");

		return !wired_passwords_failed(error, reason) && !*reason;
	}

	secret_password_free(secret);

	secret_password_clear_sync(wired_passwords_schema(), NULL, &error, "service", service, "bookmark", name, NULL);

	return !wired_passwords_failed(error, reason);
}

#endif

#endif

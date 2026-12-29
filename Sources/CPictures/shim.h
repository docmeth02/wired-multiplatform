// Decodes pictures with the decoders of the system. Those of others must have a usual format. Included by Swift.

#ifndef WIRED_PICTURES_H
#define WIRED_PICTURES_H

#include <stdbool.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
	/// Of the picture as it comes.
	int maximum_width, maximum_height;
	long long maximum_area;
	/// The longer side of what is made of it. Smaller pictures keep their size.
	int pixels;
} wired_picture_limits;

/// Lines of red, green, blue and alpha without gaps, or a file. The caller frees the bytes, which are NULL if the picture can't
/// be used.
typedef struct {
	unsigned char *bytes;
	size_t size;
	int width, height;
} wired_picture;

static inline bool wired_picture_fits(long long width, long long height, wired_picture_limits limits) {
	return width > 0 && height > 0 && width <= limits.maximum_width && height <= limits.maximum_height && width * height <= limits.maximum_area;
}

/// Makes the longer side of the size that long if it is longer.
static inline void wired_picture_shrink(int *width, int *height, int pixels) {
	int longer = *width > *height ? *width : *height;

	if(longer > pixels) {
		*width = (int) ((long long) *width * pixels / longer);
		*height = (int) ((long long) *height * pixels / longer);
		*width = *width > 0 ? *width : 1;
		*height = *height > 0 ? *height : 1;
	}
}

#ifdef _WIN32

#include <windows.h>
#include <wincodec.h>

/// The header has macros for only some of the methods.
#define WIRED_CALL(object, method, ...) (object)->lpVtbl->method((object), ##__VA_ARGS__)

static const GUID wired_picture_factory_class = { 0xCACAF262, 0x9370, 0x4615, { 0xA1, 0x3B, 0x9F, 0x55, 0x39, 0xDA, 0x4C, 0x0A } };
static const GUID wired_picture_factory_interface = { 0xEC5EC8A9, 0xC395, 0x4314, { 0x9C, 0x77, 0x54, 0xD7, 0xA9, 0x35, 0xFF, 0x70 } };
static const GUID wired_picture_jpeg = { 0x19E4A5AA, 0x5662, 0x4FC5, { 0xA0, 0xC0, 0x17, 0x58, 0x02, 0x8E, 0x10, 0x57 } };
static const GUID wired_picture_png = { 0x1B7CFAF4, 0x713F, 0x473C, { 0xBB, 0xCD, 0x61, 0x37, 0x42, 0x5F, 0xAE, 0xAF } };
/// 32 bits with red first and an alpha that the colors are not multiplied with.
static const GUID wired_picture_pixels = { 0xF5C7AD2D, 0x6A8D, 0x43DD, { 0xA7, 0xA8, 0xA2, 0x99, 0x35, 0x26, 0x1A, 0xE9 } };

/// Blue first, and nothing else, as JPEG has it.
static const GUID wired_picture_photo_pixels = { 0x6FDDC324, 0x4E03, 0x4BFE, { 0xB1, 0x85, 0x3D, 0x77, 0x76, 0x8D, 0xC9, 0x0C } };

/// How a camera was held, as in EXIF.
static inline WICBitmapTransformOptions wired_picture_turn(IWICBitmapFrameDecode *frame) {
	static const WICBitmapTransformOptions turns[] = {
		WICBitmapTransformRotate0, WICBitmapTransformRotate0, WICBitmapTransformFlipHorizontal, WICBitmapTransformRotate180,
		WICBitmapTransformFlipVertical, (WICBitmapTransformOptions) (WICBitmapTransformRotate270 | WICBitmapTransformFlipHorizontal),
		WICBitmapTransformRotate90, (WICBitmapTransformOptions) (WICBitmapTransformRotate90 | WICBitmapTransformFlipHorizontal),
		WICBitmapTransformRotate270
	};
	// JPEG, TIFF and PNG each have it in a place of their own.
	static const wchar_t *const places[] = { L"/app1/ifd/{ushort=274}", L"/ifd/{ushort=274}", L"/eXIf/ifd/{ushort=274}" };
	IWICMetadataQueryReader *reader = NULL;
	WICBitmapTransformOptions turn = WICBitmapTransformRotate0;

	if(FAILED(WIRED_CALL(frame, GetMetadataQueryReader, &reader)))
		return turn;

	for(size_t place = 0; place < sizeof(places) / sizeof(places[0]); place++) {
		PROPVARIANT value;

		memset(&value, 0, sizeof(value));

		if(SUCCEEDED(WIRED_CALL(reader, GetMetadataByName, places[place], &value)) && value.vt == VT_UI2 &&
		   value.uiVal < sizeof(turns) / sizeof(turns[0]))
			turn = turns[value.uiVal];

		PropVariantClear(&value);
	}

	WIRED_CALL(reader, Release);

	return turn;
}

static inline wired_picture wired_picture_read(const unsigned char *bytes, size_t length, wired_picture_limits limits) {
	IWICImagingFactory *factory = NULL;
	IWICStream *input = NULL;
	IWICBitmapDecoder *decoder = NULL;
	IWICBitmapFrameDecode *frame = NULL;
	IWICBitmapScaler *scaler = NULL;
	IWICFormatConverter *converter = NULL;
	IWICBitmap *bitmap = NULL;
	IWICBitmapFlipRotator *rotator = NULL;
	wired_picture result = { NULL, 0, 0, 0 };
	UINT width = 0, height = 0;
	HRESULT started;

	if(length > 0x7FFFFFFF)
		return result;

	// This thread may have been set up in the other way already, which is fine.
	started = CoInitializeEx(NULL, COINIT_MULTITHREADED);

	if(SUCCEEDED(CoCreateInstance(&wired_picture_factory_class, NULL, CLSCTX_INPROC_SERVER, &wired_picture_factory_interface, (void **) &factory)) &&
	   SUCCEEDED(WIRED_CALL(factory, CreateStream, &input)) &&
	   SUCCEEDED(WIRED_CALL(input, InitializeFromMemory, (BYTE *) bytes, (DWORD) length)) &&
	   SUCCEEDED(WIRED_CALL(factory, CreateDecoderFromStream, (IStream *) input, NULL, WICDecodeMetadataCacheOnDemand, &decoder)) &&
	   SUCCEEDED(WIRED_CALL(decoder, GetFrame, 0, &frame)) &&
	   SUCCEEDED(WIRED_CALL(frame, GetSize, &width, &height)) &&
	   wired_picture_fits(width, height, limits)) {
		int new_width = (int) width, new_height = (int) height;

		wired_picture_shrink(&new_width, &new_height, limits.pixels);

		if(SUCCEEDED(WIRED_CALL(factory, CreateBitmapScaler, &scaler)) &&
		   SUCCEEDED(WIRED_CALL(scaler, Initialize, (IWICBitmapSource *) frame, new_width, new_height, WICBitmapInterpolationModeFant)) &&
		   SUCCEEDED(WIRED_CALL(factory, CreateFormatConverter, &converter)) &&
		   SUCCEEDED(WIRED_CALL(converter, Initialize, (IWICBitmapSource *) scaler, &wired_picture_pixels, WICBitmapDitherTypeNone, NULL, 0,
				WICBitmapPaletteTypeCustom)) &&
		   // Turning it asks for the lines in another order, which would decode it again for each.
		   SUCCEEDED(WIRED_CALL(factory, CreateBitmapFromSource, (IWICBitmapSource *) converter, WICBitmapCacheOnLoad, &bitmap)) &&
		   SUCCEEDED(WIRED_CALL(factory, CreateBitmapFlipRotator, &rotator)) &&
		   SUCCEEDED(WIRED_CALL(rotator, Initialize, (IWICBitmapSource *) bitmap, wired_picture_turn(frame))) &&
		   SUCCEEDED(WIRED_CALL(rotator, GetSize, &width, &height))) {
			size_t size = (size_t) width * height * 4;

			result.width = (int) width;
			result.height = (int) height;
			result.bytes = (unsigned char *) malloc(size);

			if(result.bytes && SUCCEEDED(WIRED_CALL(rotator, CopyPixels, NULL, width * 4, (UINT) size, result.bytes))) {
				result.size = size;
			} else {
				free(result.bytes);
				result.bytes = NULL;
			}
		}
	}

	if(rotator) WIRED_CALL(rotator, Release);
	if(bitmap) WIRED_CALL(bitmap, Release);
	if(converter) WIRED_CALL(converter, Release);
	if(scaler) WIRED_CALL(scaler, Release);
	if(frame) WIRED_CALL(frame, Release);
	if(decoder) WIRED_CALL(decoder, Release);
	if(input) WIRED_CALL(input, Release);
	if(factory) WIRED_CALL(factory, Release);

	if(SUCCEEDED(started))
		CoUninitialize();

	return result;
}

/// The size of the first image before any rotation, without decoding it. It is 0 if the system can't read this.
static inline wired_picture wired_picture_size_of(const unsigned char *bytes, size_t length) {
	IWICImagingFactory *factory = NULL;
	IWICStream *input = NULL;
	IWICBitmapDecoder *decoder = NULL;
	IWICBitmapFrameDecode *frame = NULL;
	wired_picture result = { NULL, 0, 0, 0 };
	UINT width = 0, height = 0;
	HRESULT started;

	if(length > 0x7FFFFFFF)
		return result;

	started = CoInitializeEx(NULL, COINIT_MULTITHREADED);

	if(SUCCEEDED(CoCreateInstance(&wired_picture_factory_class, NULL, CLSCTX_INPROC_SERVER, &wired_picture_factory_interface, (void **) &factory)) &&
	   SUCCEEDED(WIRED_CALL(factory, CreateStream, &input)) &&
	   SUCCEEDED(WIRED_CALL(input, InitializeFromMemory, (BYTE *) bytes, (DWORD) length)) &&
	   SUCCEEDED(WIRED_CALL(factory, CreateDecoderFromStream, (IStream *) input, NULL, WICDecodeMetadataCacheOnDemand, &decoder)) &&
	   SUCCEEDED(WIRED_CALL(decoder, GetFrame, 0, &frame)) &&
	   SUCCEEDED(WIRED_CALL(frame, GetSize, &width, &height)) && width <= 0x7FFFFFFF && height <= 0x7FFFFFFF) {
		result.width = (int) width;
		result.height = (int) height;
	}

	if(frame) WIRED_CALL(frame, Release);
	if(decoder) WIRED_CALL(decoder, Release);
	if(input) WIRED_CALL(input, Release);
	if(factory) WIRED_CALL(factory, Release);

	if(SUCCEEDED(started))
		CoUninitialize();

	return result;
}

/// Makes a JPEG file of the lines, with a quality up to 100, or a PNG file.
static inline wired_picture wired_picture_write(const unsigned char *pixels, int width, int height, bool is_photo, int quality) {
	IWICImagingFactory *factory = NULL;
	IWICBitmap *bitmap = NULL;
	IWICFormatConverter *converter = NULL;
	IWICBitmapEncoder *encoder = NULL;
	IWICBitmapFrameEncode *encoded = NULL;
	IPropertyBag2 *options = NULL;
	IStream *output = NULL;
	HGLOBAL memory = NULL;
	wired_picture result = { NULL, 0, width, height };
	WICPixelFormatGUID format = is_photo ? wired_picture_photo_pixels : wired_picture_pixels;
	HRESULT started;

	if(width <= 0 || height <= 0 || (long long) width * height * 4 > 0x7FFFFFFF)
		return result;

	started = CoInitializeEx(NULL, COINIT_MULTITHREADED);

	if(SUCCEEDED(CoCreateInstance(&wired_picture_factory_class, NULL, CLSCTX_INPROC_SERVER, &wired_picture_factory_interface, (void **) &factory)) &&
	   SUCCEEDED(WIRED_CALL(factory, CreateBitmapFromMemory, width, height, &wired_picture_pixels, width * 4, (UINT) width * height * 4, (BYTE *) pixels, &bitmap)) &&
	   SUCCEEDED(WIRED_CALL(factory, CreateFormatConverter, &converter)) &&
	   SUCCEEDED(WIRED_CALL(converter, Initialize, (IWICBitmapSource *) bitmap, &format, WICBitmapDitherTypeNone, NULL, 0, WICBitmapPaletteTypeCustom)) &&
	   SUCCEEDED(CreateStreamOnHGlobal(NULL, TRUE, &output)) &&
	   SUCCEEDED(WIRED_CALL(factory, CreateEncoder, is_photo ? &wired_picture_jpeg : &wired_picture_png, NULL, &encoder)) &&
	   SUCCEEDED(WIRED_CALL(encoder, Initialize, output, WICBitmapEncoderNoCache)) &&
	   SUCCEEDED(WIRED_CALL(encoder, CreateNewFrame, &encoded, &options))) {
		bool is_ready = true;

		if(is_photo) {
			PROPBAG2 option;
			VARIANT value;

			memset(&option, 0, sizeof(option));
			memset(&value, 0, sizeof(value));
			option.pstrName = (LPOLESTR) L"ImageQuality";
			value.vt = VT_R4;
			value.fltVal = quality / 100.0f;
			is_ready = SUCCEEDED(WIRED_CALL(options, Write, 1, &option, &value));
		}

		if(is_ready && SUCCEEDED(WIRED_CALL(encoded, Initialize, options)) &&
		   SUCCEEDED(WIRED_CALL(encoded, SetSize, width, height)) &&
		   SUCCEEDED(WIRED_CALL(encoded, SetPixelFormat, &format)) &&
		   SUCCEEDED(WIRED_CALL(encoded, WriteSource, (IWICBitmapSource *) converter, NULL)) &&
		   SUCCEEDED(WIRED_CALL(encoded, Commit)) &&
		   SUCCEEDED(WIRED_CALL(encoder, Commit)) &&
		   SUCCEEDED(GetHGlobalFromStream(output, &memory))) {
			STATSTG info;
			void *content = GlobalLock(memory);

			if(content && SUCCEEDED(WIRED_CALL(output, Stat, &info, STATFLAG_NONAME)) &&
			   (result.bytes = (unsigned char *) malloc((size_t) info.cbSize.QuadPart))) {
				result.size = (size_t) info.cbSize.QuadPart;
				memcpy(result.bytes, content, result.size);
			}

			if(content)
				GlobalUnlock(memory);
		}
	}

	if(options) WIRED_CALL(options, Release);
	if(encoded) WIRED_CALL(encoded, Release);
	if(encoder) WIRED_CALL(encoder, Release);
	if(output) WIRED_CALL(output, Release);
	if(converter) WIRED_CALL(converter, Release);
	if(bitmap) WIRED_CALL(bitmap, Release);
	if(factory) WIRED_CALL(factory, Release);

	if(SUCCEEDED(started))
		CoUninitialize();

	return result;
}

#else

#include <gdk-pixbuf/gdk-pixbuf.h>

typedef struct {
	wired_picture_limits limits;
	bool fits;
} wired_picture_check;

/// Called before anything is decoded.
static inline void wired_picture_size_known(GdkPixbufLoader *loader, int width, int height, gpointer data) {
	wired_picture_check *check = (wired_picture_check *) data;

	check->fits = wired_picture_fits(width, height, check->limits);

	if(check->fits)
		wired_picture_shrink(&width, &height, check->limits.pixels);

	// With a size of 0 nothing is decoded, also in formats that can't be decoded in another size.
	gdk_pixbuf_loader_set_size(loader, check->fits ? width : 0, check->fits ? height : 0);
}

static inline wired_picture wired_picture_read(const unsigned char *bytes, size_t length, wired_picture_limits limits) {
	wired_picture_check check = { limits, false };
	wired_picture result = { NULL, 0, 0, 0 };
	GdkPixbufLoader *loader;
	bool read;

	loader = gdk_pixbuf_loader_new();
	g_signal_connect(loader, "size-prepared", G_CALLBACK(wired_picture_size_known), &check);

	read = gdk_pixbuf_loader_write(loader, bytes, length, NULL);
	// It has to be closed in any case.
	read = gdk_pixbuf_loader_close(loader, NULL) && read;

	if(read && check.fits && gdk_pixbuf_loader_get_pixbuf(loader)) {
		GdkPixbuf *picture = gdk_pixbuf_apply_embedded_orientation(gdk_pixbuf_loader_get_pixbuf(loader));
		int width, height;

		// There may be no memory for it.
		if(!picture) {
			g_object_unref(loader);

			return result;
		}

		width = gdk_pixbuf_get_width(picture);
		height = gdk_pixbuf_get_height(picture);
		wired_picture_shrink(&width, &height, limits.pixels);

		// Not every format is decoded in the size that was asked for.
		if(width != gdk_pixbuf_get_width(picture)) {
			GdkPixbuf *smaller = gdk_pixbuf_scale_simple(picture, width, height, GDK_INTERP_BILINEAR);

			g_object_unref(picture);
			picture = smaller;
		}

		result.width = width;
		result.height = height;

		if(picture && (result.bytes = (unsigned char *) malloc((size_t) width * height * 4))) {
			GdkPixbuf *four_bytes = gdk_pixbuf_get_has_alpha(picture) ? (GdkPixbuf *) g_object_ref(picture) : gdk_pixbuf_add_alpha(picture, FALSE, 0, 0, 0);
			const guint8 *lines = four_bytes ? gdk_pixbuf_read_pixels(four_bytes) : NULL;

			if(lines)
				result.size = (size_t) width * height * 4;

			for(int line = 0; lines && line < height; line++)
				memcpy(result.bytes + (size_t) line * width * 4, lines + (size_t) line * gdk_pixbuf_get_rowstride(four_bytes), (size_t) width * 4);

			if(!lines) {
				free(result.bytes);
				result.bytes = NULL;
			}

			g_clear_object(&four_bytes);
		}

		g_clear_object(&picture);
	}

	g_object_unref(loader);

	return result;
}

static inline void wired_picture_size_found(GdkPixbufLoader *loader, int width, int height, gpointer data) {
	wired_picture *found = (wired_picture *) data;

	found->width = width;
	found->height = height;
	gdk_pixbuf_loader_set_size(loader, 0, 0);
}

/// The size of the first image before any rotation, without decoding it. It is 0 if the system can't read this.
static inline wired_picture wired_picture_size_of(const unsigned char *bytes, size_t length) {
	wired_picture result = { NULL, 0, 0, 0 };
	GdkPixbufLoader *loader = gdk_pixbuf_loader_new();

	g_signal_connect(loader, "size-prepared", G_CALLBACK(wired_picture_size_found), &result);

	// Not everything at once, which some formats would decode in spite of the size.
	for(size_t offset = 0; offset < length && result.width == 0; offset += 4096) {
		if(!gdk_pixbuf_loader_write(loader, bytes + offset, MIN(length - offset, 4096), NULL))
			break;
	}

	gdk_pixbuf_loader_close(loader, NULL);
	g_object_unref(loader);

	return result;
}

/// Makes a JPEG file of the lines, with a quality up to 100, or a PNG file.
static inline wired_picture wired_picture_write(const unsigned char *pixels, int width, int height, bool is_photo, int quality) {
	wired_picture result = { NULL, 0, width, height };
	GdkPixbuf *picture;
	gchar *file = NULL, number[16];
	gsize size = 0;
	gboolean written;

	if(width <= 0 || height <= 0 || width > G_MAXINT / 4)
		return result;

	picture = gdk_pixbuf_new_from_data(pixels, GDK_COLORSPACE_RGB, TRUE, 8, width, height, width * 4, NULL, NULL);
	g_snprintf(number, sizeof(number), "%d", quality);
	written = is_photo ? gdk_pixbuf_save_to_buffer(picture, &file, &size, "jpeg", NULL, "quality", number, NULL)
		: gdk_pixbuf_save_to_buffer(picture, &file, &size, "png", NULL, NULL);

	if(written && (result.bytes = (unsigned char *) malloc(size))) {
		memcpy(result.bytes, file, size);
		result.size = size;
	}

	g_free(file);
	g_object_unref(picture);

	return result;
}

#endif

#endif

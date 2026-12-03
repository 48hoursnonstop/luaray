#include "lua_zip.h"
#include <stdint.h>
#include <zlib.h>

#define ZIP_CODEC_MT "luaray.zip.codec"

typedef enum { CODEC_CLOSED, CODEC_DEFLATE, CODEC_INFLATE } codec_mode;

typedef struct {
    z_stream stream;
    codec_mode mode;
} zip_codec;

static void finish(zip_codec *codec)
{
    if (codec->mode == CODEC_DEFLATE) deflateEnd(&codec->stream);
    if (codec->mode == CODEC_INFLATE) inflateEnd(&codec->stream);
    codec->mode = CODEC_CLOSED;
}

static int codec_gc(lua_State *L)
{
    finish(luaL_checkudata(L, 1, ZIP_CODEC_MT));
    return 0;
}

static zip_codec *start(lua_State *L, codec_mode mode)
{
    /* Root the stream before any Lua allocations can interrupt the codec. */
    zip_codec *codec = lua_newuserdatauv(L, sizeof *codec, 0);
    *codec = (zip_codec){0};
    if (luaL_newmetatable(L, ZIP_CODEC_MT)) {
        lua_pushcfunction(L, codec_gc);
        lua_setfield(L, -2, "__gc");
    }
    lua_setmetatable(L, -2);
    int status = mode == CODEC_DEFLATE
                 ? deflateInit2(&codec->stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED,
                                -MAX_WBITS, 8, Z_DEFAULT_STRATEGY)
                 : inflateInit2(&codec->stream, -MAX_WBITS);
    if (status != Z_OK) luaL_error(L, "could not initialize ZIP codec: %s", zError(status));
    codec->mode = mode;
    return codec;
}

static const Bytef *zip_bytes(lua_State *L, int index, size_t *length)
{
    luaL_checktype(L, index, LUA_TSTRING);
    return (const Bytef *)lua_tolstring(L, index, length);
}

static void append_chunk(lua_State *L, lua_Integer *index, const Bytef *bytes, size_t size)
{
    if (size == 0) return;
    lua_pushlstring(L, (const char *)bytes, size);
    lua_seti(L, -2, ++*index);
}

static void supply_input(z_stream *stream, const Bytef *bytes, size_t length, size_t *supplied)
{
    if (stream->avail_in || *supplied == length) return;
    size_t remaining = length - *supplied;
    uInt count = remaining > 65536 ? 65536 : (uInt)remaining;
    stream->next_in = (Bytef *)(bytes + *supplied);
    stream->avail_in = count;
    *supplied += count;
}

int ln_lua_zip_crc32(lua_State *L)
{
    size_t length;
    const Bytef *bytes = zip_bytes(L, 1, &length);
    uLong checksum = crc32_z(0, bytes, length);
    if (lua_type(L, 2) > LUA_TNIL) {
        bytes = zip_bytes(L, 2, &length);
        checksum = crc32_z(checksum, bytes, length);
    }
    lua_pushinteger(L, (lua_Integer)checksum);
    return 1;
}

int ln_lua_zip_deflate(lua_State *L)
{
    size_t lengths[2];
    const Bytef *parts[2];
    for (int i = 0; i < 2; ++i) {
        parts[i] = zip_bytes(L, i + 1, &lengths[i]);
    }
    zip_codec *codec = start(L, CODEC_DEFLATE);
    z_stream *stream = &codec->stream;
    lua_createtable(L, 0, 0);
    lua_Integer index = 0;
    Bytef output[32768];
    for (int i = 0; i < 2; ++i) {
        if (i == 0 && lengths[i] == 0) continue;
        size_t supplied = 0;
        int status;
        do {
            supply_input(stream, parts[i], lengths[i], &supplied);
            int flush = i == 1 && supplied == lengths[i] ? Z_FINISH : Z_NO_FLUSH;
            stream->next_out = output;
            stream->avail_out = sizeof output;
            status = deflate(stream, flush);
            if (status != Z_OK && status != Z_STREAM_END) {
                finish(codec);
                return luaL_error(L, "ZIP Deflate failed: %s", zError(status));
            }
            append_chunk(L, &index, output, sizeof output - stream->avail_out);
        } while (status != Z_STREAM_END && (supplied < lengths[i] || stream->avail_in || i == 1));
    }
    finish(codec);
    return 1;
}

int ln_lua_zip_inflate(lua_State *L)
{
    size_t length;
    const Bytef *bytes = zip_bytes(L, 1, &length);
    lua_Integer expected = luaL_checkinteger(L, 2);
    if (expected < 0 || (uint64_t)expected > SIZE_MAX)
        return luaL_error(L, "ZIP member exceeds native decoding range");

    zip_codec *codec = start(L, CODEC_INFLATE);
    z_stream *stream = &codec->stream;
    lua_createtable(L, 0, 0);
    lua_Integer index = 0;
    size_t remaining = (size_t)expected;
    size_t supplied = 0;
    Bytef output[32768];
    int status;
    do {
        supply_input(stream, bytes, length, &supplied);
        stream->next_out = output;
        stream->avail_out = sizeof output;
        status = inflate(stream, Z_NO_FLUSH);
        if (status != Z_OK && status != Z_STREAM_END) {
            finish(codec);
            return luaL_error(L, "invalid ZIP Deflate stream: %s", zError(status));
        }
        size_t count = sizeof output - stream->avail_out;
        if (count > remaining) {
            finish(codec);
            return luaL_error(L, "ZIP member expanded past its declared size");
        }
        remaining -= count;
        append_chunk(L, &index, output, count);
    } while (status != Z_STREAM_END);
    int extra_input = stream->avail_in || supplied < length;
    finish(codec);
    if (remaining || extra_input)
        return luaL_error(L, "ZIP Deflate stream does not match its declared sizes");
    return 1;
}

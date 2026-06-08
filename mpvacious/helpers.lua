--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Various helper functions.
]]

local mp = require('mp')
local msg = require('mp.msg')
local utils = require('mp.utils')
local this = {}

this.unpack = unpack and unpack or table.unpack

function this.noop()
    return
end

function this.remove_all_spaces(str)
    return str:gsub('%s*', '')
end

function this.as_callback(fn, ...)
    --- Convenience utility.
    local args = { ... }
    return function()
        return fn(this.unpack(args))
    end
end

function this.table_get(table, key, default)
    if table[key] == nil then
        return default or 'nil'
    else
        return table[key]
    end
end

function this.max_num(table)
    local max = table[1]
    for _, value in ipairs(table) do
        if value > max then
            max = value
        end
    end
    return max
end

function this.get_last_n_added_notes(note_ids, n)
    table.sort(note_ids)
    return { this.unpack(note_ids, math.max(#note_ids - n + 1, 1), #note_ids) }
end

function this.contains(table, element)
    for _, contained in pairs(table) do
        if element == contained then
            return true
        end
    end
    return false
end

function this.minutes_ago(m)
    return (os.time() - 60 * m) * 1000
end

function this.is_wayland()
    return os.getenv('WAYLAND_DISPLAY') ~= nil
end

function this.is_win()
    return mp.get_property('options/vo-mmcss-profile') ~= nil
end

function this.is_mac()
    return mp.get_property('options/macos-force-dedicated-gpu') ~= nil
end

function this.is_gnu()
    return not this.is_win() and not this.is_mac()
end

local function map(tab, func)
    local t = {}
    for k, v in pairs(tab) do
        t[k] = func(v)
    end
    return t
end

local function args_as_str(args)
    local function single_quote(str)
        return string.format("'%s'", str)
    end
    return table.concat(map(args, single_quote), " ")
end

--- Parameters: args, completion_fn, override_settings, suppress_log
--- if `completion_fn` is passed, the command is ran asynchronously,
--- and upon completion, `completion_fn` is called to process the results.
--- https://github.com/mpv-player/mpv/blob/master/DOCS/man/lua.rst#mp-functions
function this.subprocess(o)
    if not o.suppress_log then
        msg.info("Executing: " .. args_as_str(o.args))
    end
    local command_native = type(o.completion_fn) == 'function' and mp.command_native_async or mp.command_native
    local command_table = {
        name = "subprocess",
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
        args = o.args
    }
    if not this.is_empty(o.override_settings) then
        for k, v in pairs(o.override_settings) do
            command_table[k] = v
        end
    end
    return command_native(command_table, o.completion_fn)
end

--- Parameters:, args, completion_fn, suppress_log
function this.subprocess_detached(o)
    o.override_settings = {
        detach = true,
        capture_stdout = false,
        capture_stderr = false,
    }
    return this.subprocess(o)
end

function this.is_empty(var)
    return var == nil or var == '' or (type(var) == 'table' and next(var) == nil)
end

function this.contains_non_latin_letters(str)
    return str:match("[^%c%p%s%w—]")
end

function this.capitalize_first_letter(string)
    return string:gsub("^%l", string.upper)
end

function this.remove_leading_trailing_spaces(str)
    return str:gsub('^%s*(.-)%s*$', '%1')
end

function this.remove_leading_trailing_dashes(str)
    return str:gsub('^[%-_]*(.-)[%-_]*$', '%1')
end

function this.remove_text_in_parentheses(str)
    -- Remove text like （泣き声） or （ドアの開く音）
    -- No deletion is performed if there's no text after the parentheses.
    -- Note: the modifier `-´ matches zero or more occurrences.
    -- However, instead of matching the longest sequence, it matches the shortest one.
    return str:gsub('(%b())(.)', '%2'):gsub('(（.-）)(.)', '%2')
end

function this.remove_newlines(str)
    return str:gsub('[\n\r]+', ' ')
end

function this.normalize_spaces(str)
    -- replace sequences of ASCII spaces or full-width ideographic spaces with a single ASCII space
    return str:gsub('　+', ' '):gsub('  +', " ")
end

function this.trim(str)
    str = this.remove_leading_trailing_spaces(str)
    str = this.remove_text_in_parentheses(str)
    str = this.remove_newlines(str)
    str = this.normalize_spaces(str)
    return str
end

function this.str_replace(s, old, new, max_repl)
    if this.is_empty(old) then
        return s
    end

    local out = {}
    local search_from = 1
    local replaced_count = 0

    while true do
        -- returns the indices of s where this occurrence starts and ends. nil otherwise
        local occurrence_start, occurrence_end = string.find(s, old, search_from, true) -- plain=true for literal search
        if not occurrence_start then
            table.insert(out, s:sub(search_from))
            break
        end
        -- insert everything until the found occurrence
        table.insert(out, s:sub(search_from, occurrence_start - 1))
        -- insert the found occurrence
        table.insert(out, new)
        -- move the pointer past the found occurrence
        search_from = occurrence_end + 1
        replaced_count = replaced_count + 1
        if max_repl and replaced_count >= max_repl then
            table.insert(out, s:sub(search_from))
            break
        end
    end
    return table.concat(out)
end

function this.replace_key_value_pairs(text, entities)
    if this.is_empty(text) then
        return text
    end
    for entity, replacement in pairs(entities) do
        text = this.str_replace(text, entity, replacement)
    end
    return text
end

this.escape_special_characters = (function()
    local entities = {
        ['&'] = '&amp;',
        ['"'] = '&quot;',
        ["'"] = '&apos;',
        ['<'] = '&lt;',
        ['>'] = '&gt;',
    }
    return function(text)
        -- Unescape first to ensure idempotency. Calling escape on already-escaped text should be a no-op.
        text = this.unescape_special_characters(text)
        -- Use gsub here to avoid double-replacing, resulting in: Expected 'that&apos;s', got 'that&amp;apos;s'
        return text:gsub('[&"\'<>]', entities)
    end
end)()

this.unescape_special_characters = (function()
    local entities = {
        ['&apos;'] = "'",
        ['&#39;'] = "'",
        ['&quot;'] = '"',
        ['&lt;'] = '<',
        ['&gt;'] = '>',
        ['&amp;'] = '&',
    }
    return function(text)
        return this.replace_key_value_pairs(text, entities)
    end
end)()

function this.remove_extension(filename)
    return filename:gsub('%.%w+$', '')
end

function this.remove_special_characters(str)
    return str:gsub('[%c%p%s]', ''):gsub('　', '')
end

function this.remove_text_in_brackets(str)
    return str:gsub('%b[]', ''):gsub('【.-】', '')
end

function this.remove_filename_text_in_parentheses(str)
    return str:gsub('%b()', ''):gsub('（.-）', '')
end

function this.remove_html_tags(str)
    return str:gsub('<[^<>]+>', '')
end

function this.remove_common_resolutions(str)
    -- Also removes empty leftover parentheses and brackets.
    return str:gsub("2160p", ""):gsub("1080p", ""):gsub("720p", ""):gsub("576p", ""):gsub("480p", ""):gsub("%(%)", ""):gsub("%[%]", "")
end

function this.human_readable_time(seconds)
    if type(seconds) ~= 'number' or seconds < 0 then
        return 'empty'
    end

    local parts = {
        h = math.floor(seconds / 3600),
        m = math.floor(seconds / 60) % 60,
        s = math.floor(seconds % 60),
        ms = math.floor((seconds * 1000) % 1000),
    }

    local ret = string.format("%02dm%02ds%03dms", parts.m, parts.s, parts.ms)

    if parts.h > 0 then
        ret = string.format('%dh%s', parts.h, ret)
    end

    return ret
end

function this.get_episode_number(filename)
    -- Reverses the filename to start the search from the end as the media title might contain similar numbers.
    local filename_reversed = filename:reverse()

    local ep_num_patterns = {
        "[%s_](%d?%d?%d)[pP]?[eE]", -- Starting with E or EP (case-insensitive). "Example Series S01E01 [94Z295D1]"
        "^(%d?%d?%d)[pP]?[eE]", -- Starting with E or EP (case-insensitive) at the end of filename. "Example Series S01E01"
        "%)(%d?%d?%d)%(", -- Surrounded by parentheses. "Example Series (12)"
        "%](%d?%d?%d)%[", -- Surrounded by brackets. "Example Series [01]"
        "%s(%d?%d?%d)%s", -- Surrounded by whitespace. "Example Series 124 [1080p 10-bit]"
        "_(%d?%d?%d)_", -- Surrounded by underscores. "Example_Series_04_1080p"
        "^(%d?%d?%d)[%s_]", -- Ending to the episode number. "Example Series 124"
        "(%d?%d?%d)%-edosipE", -- Prepended by "Episode-". "Example Episode-165"
    }

    local s, e, episode_num
    for _, pattern in pairs(ep_num_patterns) do
        s, e, episode_num = string.find(filename_reversed, pattern)
        if not this.is_empty(episode_num) then
            return #filename - e, #filename - s, episode_num:reverse()
        end
    end
end

function this.notify(message, level, duration)
    level = level or 'info'
    duration = duration or 1
    msg[level](message)
    mp.osd_message(message, duration)
end

function this.get_active_track(track_type)
    -- track_type == audio|sub
    for _, track in pairs(mp.get_property_native('track-list')) do
        if track.type == track_type and track.selected == true then
            return track
        end
    end
    return nil
end

function this.has_video_track()
    return mp.get_property_native('vid') ~= false
end

function this.has_audio_track()
    return mp.get_property_native('aid') ~= false
end

--- Return True if 'pattern' can be found in 'str'.
--- Matching is case-insensitive.
--- If 'search_plain' is True, turns off the pattern matching facilities.
function this.str_contains(str, pattern, search_plain)
    return not this.is_empty(str) and string.find(string.lower(str), string.lower(pattern), 1, search_plain) ~= nil
end

--- Return True if 'substr' is a substring of 'str'.
--- Matching is case-insensitive.
--- Plain search is used ==> turns off the pattern matching facilities.
function this.is_substr(str, substr)
    return this.str_contains(str, substr, true)
end

function this.filter(arr, func)
    local filtered = {}
    for _, elem in ipairs(arr) do
        if func(elem) == true then
            table.insert(filtered, elem)
        end
    end
    return filtered
end

function this.file_exists(filepath)
    if not this.is_empty(filepath) then
        local info = utils.file_info(filepath)
        if info and info.is_file and info.size > 0 then
            return true
        end
    end
    return false
end

function this.repr(value)
    if type(value) == 'table' then
        return utils.format_json(value)
    else
        return value
    end
end

function this.equal(first, last)
    --- Test whether two values are equal
    return this.repr(first) == this.repr(last)
end

function this.get_loaded_tracks(track_type)
    --- Return all sub tracks, audio tracks, etc.
    local function tracks_equal(track)
        return track.type == track_type
    end
    return this.filter(mp.get_property_native('track-list'), tracks_equal)
end

function this.assert_equals(actual, expected)
    if this.equal(actual, expected) == false then
        error(string.format("TEST FAILED: Expected '%s', got '%s'", this.repr(expected), this.repr(actual)))
    end
end

function this.deep_copy(obj, seen)
    -- Handle non-tables and previously-seen tables.
    if type(obj) ~= 'table' then
        return obj
    end
    if seen and seen[obj] then
        return seen[obj]
    end

    -- New table; mark it as seen and copy recursively.
    local s = seen or {}
    local res = {}
    s[obj] = res
    for k, v in pairs(obj) do
        res[this.deep_copy(k, s)] = this.deep_copy(v, s)
    end
    return setmetatable(res, getmetatable(obj))
end

function this.shallow_copy(from, to)
    if type(from) ~= 'table' then
        return from
    end
    to = to or {}
    for key, value in pairs(from) do
        to[key] = value
    end
    return to
end

function this.join_lists(...)
    -- take many lists and output one list.
    local result = {}
    for _, list in ipairs({ ... }) do
        for _, item in ipairs(list) do
            table.insert(result, item)
        end
    end
    return result
end

function this.join_two_sorted_lists(a1, a2)
    -- take two sorted lists and output one sorted list.
    local result = {}
    local idx1, idx2 = 1, 1

    -- Merge elements while both lists have elements
    while idx1 <= #a1 and idx2 <= #a2 do
        if a1[idx1] < a2[idx2] then
            table.insert(result, a1[idx1])
            idx1 = idx1 + 1
        else
            table.insert(result, a2[idx2])
            idx2 = idx2 + 1
        end
    end

    -- Add remaining elements from a1, if any
    while idx1 <= #a1 do
        table.insert(result, a1[idx1])
        idx1 = idx1 + 1
    end

    -- Add remaining elements from a2, if any
    while idx2 <= #a2 do
        table.insert(result, a2[idx2])
        idx2 = idx2 + 1
    end

    return result
end

function this.find_mpv_scripts_dir()
    local this_dir = mp.get_script_directory() -- this_dir points to ~/.config/mpv/scripts/mpvacious (where mpvacious is installed)
    local scripts_dir, _ = utils.split_path(this_dir) -- scripts_dir points to  ~/.config/mpv/scripts/
    return scripts_dir:gsub("/$", "")
end

function this.find_mpv_config_directory()
    --- Return the directory where mpv.conf and input.conf are saved.
    local mpv_config_dir, _ = utils.split_path(this.find_mpv_scripts_dir()) -- mpv_config_dir points to ~/.config/mpv/
    return mpv_config_dir:gsub("/$", "")
end

function this.find_mpv_script_opts_directory()
    --- Return the directory where mpv user-scripts store their config files.
    --- Example: ~/.config/mpv/script-opts
    return utils.join_path(this.find_mpv_config_directory(), "script-opts")
end

local function searchpath_lua51_fallback(name, path)
    --- mpv may embed Lua 5.1/LuaJIT, whe-re package.searchpath is unavailable.
    --- This affects common builds such as Homebrew mpv on macOS, which links
    --- against a Lua 5.1-compatible runtime.
    local module_file = name:gsub("%.", "/")

    for template in path:gmatch("[^;]+") do
        local candidate = template:gsub("%?", module_file)
        local file = io.open(candidate, "r")

        if file ~= nil then
            file:close()
            return candidate
        end
    end

    return nil
end

function this.maybe_require(module_name)
    --- Example: ~/.config/mpv/scripts/mpvacious_custom_subtitle_filter/custom_subtitle_filter.lua

    -- Make path to directory ~/.config/mpv/scripts/mpvacious_custom_subtitle_filter
    local external_scripts_path = utils.join_path(this.find_mpv_scripts_dir(), "mpvacious_" .. module_name)
    local search_template = external_scripts_path .. "/?.lua;"
    local searchpath = package.searchpath or searchpath_lua51_fallback
    local module_path = searchpath(module_name, search_template)

    if not module_path then
        return nil
    end

    local original_package_path = package.path
    package.path = search_template .. package.path

    local ok, loaded_module = pcall(require, module_name)

    package.path = original_package_path

    if not ok then
        this.notify(
                string.format(
                        "Failed to load module '%s' from '%s'. Error: %s",
                        module_name,
                        module_path,
                        tostring(loaded_module)
                ),
                "error",
                5
        )
        return nil
    end

    return loaded_module
end

function this.find_insertion_point(list, new)
    local low = 1
    local high = #list + 1
    while low < high do
        local mid = math.floor((low + high) / 2)
        if list[mid] > new then
            high = mid
        else
            low = mid + 1
        end
    end
    return low
end

function this.adjacent_items(list, index, before_count, after_count)
    local ret = {}
    local start_idx = index - before_count
    local end_idx = index + after_count
    if start_idx < 1 then
        end_idx = end_idx + math.abs(1 - start_idx)
    end
    if end_idx > #list then
        start_idx = start_idx - math.abs(#list - end_idx)
    end
    for idx = math.max(1, start_idx), math.min(end_idx, #list) do
        table.insert(ret, { idx = idx, item = list[idx] })
    end
    return ret
end

function this.is_lower(s)
    return string.lower(s) == s
end

--- Get byte count of utf-8 character at index i in str
--- https://github.com/tomasklaen/uosc/blob/bc6cf419ba820a80df33960789813dad8e6f34a2/src/uosc/lib/text.lua#L52
function this.utf8_char_bytes(str, i)
    local char_byte = str:byte(i)
    local max_bytes = #str - i + 1
    if char_byte < 0xC0 then
        return math.min(max_bytes, 1)
    elseif char_byte < 0xE0 then
        return math.min(max_bytes, 2)
    elseif char_byte < 0xF0 then
        return math.min(max_bytes, 3)
    elseif char_byte < 0xF8 then
        return math.min(max_bytes, 4)
    else
        return math.min(max_bytes, 1)
    end
end

--- Creates an iterator for an utf-8 encoded string
--- Iterates over utf-8 characters instead of bytes
--- https://github.com/tomasklaen/uosc/blob/bc6cf419ba820a80df33960789813dad8e6f34a2/src/uosc/lib/text.lua#L72
function this.utf8_iter(str)
    local byte_start = 1
    return function()
        local start = byte_start
        if #str < start then
            return nil
        end
        local byte_count = this.utf8_char_bytes(str, start)
        byte_start = start + byte_count
        return start, str:sub(start, start + byte_count - 1)
    end
end

--- Like str[:n_chars] in python, but adds "…" at the end if the string is longer than n_chars.
function this.str_limit(str, n_chars)
    local ret = {}
    local size = 0
    for idx, char in this.utf8_iter(str) do
        table.insert(ret, char)
        size = size + 1
        if size >= n_chars then
            if #str > (idx + #char) then
                table.insert(ret, "…")
            end
            break
        end
    end
    return table.concat(ret)
end

function this.find_mpvacious_dir()
    -- The fallback path will be valid if the project folder is placed
    -- in mpv's scripts directory (e.g. ~/.config/mpv/scripts).
    -- This does not apply to normal installations of mpvacious.
    -- https://github.com/mpv-player/mpv/blob/master/DOCS/man/lua.rst#mputils-functions
    local default_path = mp.get_script_directory()
    -- test if version file is present
    local info = utils.file_info(utils.join_path(default_path, "version.json"))
    if info and info.is_file then
        return default_path
    end
    return utils.join_path(mp.get_script_directory(), "mpvacious")
end

--- Like pathlib.Path.read_text() but doesn't throw.
--- Returns tuple[text, error].
function this.read_text(file_path)
    local handle = io.open(file_path, 'r')
    if this.is_empty(handle) then
        return nil, "Couldn't open: " .. file_path
    end
    local text = handle:read('*all')
    handle:close()
    if this.is_empty(text) then
        return nil, "Empty file: " .. file_path
    end
    return text, nil
end

--- True if needs update, nil if versions are equal, false if installed version is newer.
function this.version_needs_update(latest_version, installed_version)
    -- Convert version strings to lists of numbers and compare them numerically
    local function version_to_list(version)
        -- Remove leading 'v' if present
        version = version:gsub("^v", "")
        local list = {}
        for num in version:gmatch("%d+") do
            table.insert(list, tonumber(num))
        end
        return list
    end

    local latest_ver_list = version_to_list(latest_version)
    local installed_ver_list = version_to_list(installed_version)

    -- Compare each component
    for i = 1, math.max(#latest_ver_list, #installed_ver_list) do
        local latest_part = latest_ver_list[i] or 0
        local installed_part = installed_ver_list[i] or 0

        if latest_part > installed_part then
            return true -- needs update
        elseif installed_part > latest_part then
            return false -- doesn't need update
        end
    end

    return nil  -- versions are equal
end

function this.run_tests()
    -- Test is_substr
    this.assert_equals(this.is_substr("abcd", "bc"), true)
    this.assert_equals(this.is_substr("abcd", "xyz"), false)
    this.assert_equals(this.is_substr("abcd", "^.*d.*$"), false)

    -- Test str_contains
    this.assert_equals(this.str_contains("abcd", "^.*d.*$"), true)
    this.assert_equals(this.str_contains("abcd", "^.*z.*$"), false)

    -- Test unescape_special_characters
    this.assert_equals(this.unescape_special_characters("that&apos;s"), "that's")
    this.assert_equals(this.unescape_special_characters("that&#39;s &amp; &quot;ok&quot;"), "that's & \"ok\"")
    this.assert_equals(this.unescape_special_characters("&lt;tag&gt;"), "<tag>")

    -- Test escape_special_characters
    this.assert_equals(this.escape_special_characters("that's"), "that&apos;s")
    this.assert_equals(this.escape_special_characters("that's & \"ok\""), "that&apos;s &amp; &quot;ok&quot;")
    this.assert_equals(this.escape_special_characters("<tag>"), "&lt;tag&gt;")
    this.assert_equals(this.escape_special_characters('&"\'<>'), "&amp;&quot;&apos;&lt;&gt;")
    this.assert_equals(this.escape_special_characters("a<b&c"), "a&lt;b&amp;c")
    this.assert_equals(this.escape_special_characters("&amp;"), "&amp;")
    this.assert_equals(this.escape_special_characters("hello world"), "hello world")
    this.assert_equals(this.escape_special_characters(""), "")
    -- Round-trip: unescape(escape(text)) should return the original text.
    this.assert_equals(this.unescape_special_characters(this.escape_special_characters("that's & \"ok\"")), "that's & \"ok\"")
    -- Idempotency: escaping an already-escaped string should be a no-op.
    this.assert_equals(this.escape_special_characters(this.escape_special_characters("that's & \"ok\"")), "that&apos;s &amp; &quot;ok&quot;")

    -- Test get_episode_number
    local ep_num_to_filename = {
        { nil, "A Whisker Away.mkv" },
        { nil, "[Placeholder] Gekijouban SHIROBAKO [Ma10p_1080p][x265_flac]" },
        { "06", "[Placeholder] Sono Bisque Doll wa Koi wo Suru - 06 [54E495D0]" },
        { "02", "(Hi10)_Kobayashi-san_Chi_no_Maid_Dragon_-_02_(BD_1080p)_(Placeholder)_(12C5D2B4)" },
        { "01", "[Placeholder] Koi to Yobu ni wa Kimochi Warui - 01 (1080p) [D517C9F0]" },
        { "01", "[Placeholder] Tsukimonogatari 01 [BD 1080p x264 10-bit FLAC] [5CD88145]" },
        { "01", "[Placeholder] 86 - Eighty Six - 01 (1080p) [1B13598F]" },
        { "00", "[Placeholder] Fate Stay Night - Unlimited Blade Works - 00 (BD 1080p Hi10 FLAC) [95590B7F]" },
        { "01", "House, M.D. S01E01 Pilot - Everybody Lies (1080p x265 Placeholder)" },
        { "165", "A Generic Episode-165" }
    }

    for _, case in pairs(ep_num_to_filename) do
        local expected, filename = this.unpack(case)
        local _, _, episode_num = this.get_episode_number(filename)
        this.assert_equals(episode_num, expected)
    end

    this.assert_equals(this.join_lists({ 1, 2 }, { 3 }, {}, { 4, 5 }), { 1, 2, 3, 4, 5 })

    local t1 = { 1, 2, 3 }
    local t2 = { 3, 4, 5 }
    this.shallow_copy(t1, t2)
    this.assert_equals(t2, t1)

    local function find_insertion_point_linear(list, new)
        for idx, value in ipairs(list) do
            if new < value then
                return idx
            end
        end
        return #list + 1
    end

    local insertion_cases = {
        { { 1, 2, 4, 5 }, 3, 3 },
        { { 1, 2, 4, 5 }, 99, 5 },
        { { 1, 2, 4, 5 }, 0, 1 },
        { { 1, 2, 4, 5 }, 2, 3 },
        { { 1, 2, 4, 5 }, 5, 5 },
        { {}, 5, 1 },
        { { 2, 2, 2, 2, 2, 2 }, 5, 7 },
    }
    for _, case in ipairs(insertion_cases) do
        local list, new_value, expected = this.unpack(case)
        local r1 = find_insertion_point_linear(list, new_value)
        local r2 = this.find_insertion_point(list, new_value)
        this.assert_equals(r1, r2)
        this.assert_equals(r2, expected)
    end

    local function _items(items)
        local ret = {}
        for _, val in ipairs(items) do
            table.insert(ret, val.item)
        end
        return ret
    end
    this.assert_equals(_items(this.adjacent_items({ 1, 2, 3 }, 2, 1, 1)), { 1, 2, 3 })
    this.assert_equals(_items(this.adjacent_items({ 1, 2, 3 }, 2, 10, 10)), { 1, 2, 3 })
    this.assert_equals(_items(this.adjacent_items({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, 10, 4, 4)), { 2, 3, 4, 5, 6, 7, 8, 9, 10 })
    this.assert_equals(_items(this.adjacent_items({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, 9, 3, 3)), { 4, 5, 6, 7, 8, 9, 10 })
    this.assert_equals(_items(this.adjacent_items({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, 1, 3, 3)), { 1, 2, 3, 4, 5, 6, 7 })

    -- GNU only:
    if this.is_gnu() then
        this.assert_equals(this.find_mpv_scripts_dir(), utils.join_path(os.getenv("HOME") or "~", '.config/mpv/scripts'))
        this.assert_equals(this.find_mpv_config_directory(), utils.join_path(os.getenv("HOME") or "~", '.config/mpv'))
    end

    -- Test str limit
    this.assert_equals(this.str_limit("報連相", 3), "報連相")
    this.assert_equals(this.str_limit("報連相", 2), "報連…")
    this.assert_equals(this.str_limit("報連相", 1), "報…")
    this.assert_equals(this.str_limit("報連相", 33), "報連相")

    -- Test version comparison
    this.assert_equals(this.version_needs_update("v1.0.0", "v1.0.0"), nil)
    this.assert_equals(this.version_needs_update("v1.0.0", "v1.0.1"), false)
    this.assert_equals(this.version_needs_update("v1.0.1", "v1.0.0"), true)
    this.assert_equals(this.version_needs_update("v1.10.0", "v1.9.0"), true)
    this.assert_equals(this.version_needs_update("v2.0.0", "v1.99.99"), true)
    this.assert_equals(this.version_needs_update("v1.0", "v1.0.0"), nil)
    this.assert_equals(this.version_needs_update("v1", "v1.0.0"), nil)
    this.assert_equals(this.version_needs_update("v26.1.30.0", "v26.1.30.1"), false)

    -- Test join_two_sorted_lists
    this.assert_equals(this.join_two_sorted_lists({ 1, 3, 5 }, { 2, 4, 6 }), { 1, 2, 3, 4, 5, 6 })
    this.assert_equals(this.join_two_sorted_lists({ 1, 2, 3 }, { 4, 5, 6 }), { 1, 2, 3, 4, 5, 6 })
    this.assert_equals(this.join_two_sorted_lists({ 4, 5, 6 }, { 1, 2, 3 }), { 1, 2, 3, 4, 5, 6 })
    this.assert_equals(this.join_two_sorted_lists({ 1, 3, 5 }, {}), { 1, 3, 5 })
    this.assert_equals(this.join_two_sorted_lists({}, { 2, 4, 6 }), { 2, 4, 6 })
    this.assert_equals(this.join_two_sorted_lists({}, {}), {})
    this.assert_equals(this.join_two_sorted_lists({ 1 }, { 2 }), { 1, 2 })
    this.assert_equals(this.join_two_sorted_lists({ 1, 1, 2 }, { 1, 3, 3 }), { 1, 1, 1, 2, 3, 3 })

    -- Test this.remove_html_tags(str)
    this.assert_equals(this.remove_html_tags("ヤツらの声に<b>現実味</b>が…"), "ヤツらの声に現実味が…")
    this.assert_equals(this.remove_html_tags("ヤツらの声に<span>現実味</span>が…"), "ヤツらの声に現実味が…")
    this.assert_equals(this.remove_html_tags("<b><b><b><b>"), "")
    this.assert_equals(this.remove_html_tags("<a href=\"test\">test</a>"), "test")

    -- Test str_replace
    this.assert_equals(this.str_replace("a.b.a", ".", "-"), "a-b-a")
    this.assert_equals(this.str_replace("ababab", "ab", "x", 2), "xxab")
    this.assert_equals(this.str_replace("%w%w%w", "%w", "_"), "___")
    this.assert_equals(this.str_replace("abcdef", "%w", "_"), "abcdef")
    this.assert_equals(this.str_replace("メイド喫茶", "メイド", "冥土"), "冥土喫茶")
end


-- 双语过滤状态
-- filter_enabled: 总开关
-- subtitle_type: nil(未判定), "bilingual"(双语), "monolingual"(纯日语)
-- jp_position: "top"(日语在上), "bottom"(日语在下)
local filter_enabled = true
local subtitle_type = nil
local jp_position = nil
local monolingual_streak = 0  -- 纯日语证据计数
local bilingual_streak = 0    -- 双语证据计数
local jp_top_count = 0        -- 日语在上的次数
local jp_bottom_count = 0     -- 日语在下的次数
local LOCK_THRESHOLD = 5      -- 锁定阈值

local function reset_detection()
    subtitle_type = nil
    jp_position = nil
    monolingual_streak = 0
    bilingual_streak = 0
    jp_top_count = 0
    jp_bottom_count = 0
end

function this.toggle_bilingual_filter()
    if not filter_enabled then
        -- 关闭状态 → 开启并重置判定
        filter_enabled = true
        reset_detection()
        mp.osd_message("双语过滤: 开启 (重新检测)", 2)
    elseif subtitle_type == nil then
        -- 开启且未锁定 → 关闭
        filter_enabled = false
        mp.osd_message("双语过滤: 关闭", 2)
    else
        -- 开启且已锁定 → 重置判定
        reset_detection()
        mp.osd_message("双语过滤: 重置检测", 2)
    end
end

-- 调试面板状态
local debug_panel_active = false
local debug_observer_registered = false

-- UTF-8 安全的字符串截断（按字符数而非字节数）
local function utf8_truncate(str, max_chars)
    if str == nil or str == "" then
        return ""
    end
    
    local char_count = 0
    local byte_pos = 1
    local len = #str
    
    while byte_pos <= len and char_count < max_chars do
        local byte = string.byte(str, byte_pos)
        local char_len
        if byte < 128 then
            char_len = 1      -- ASCII
        elseif byte < 224 then
            char_len = 2      -- 2字节 UTF-8
        elseif byte < 240 then
            char_len = 3      -- 3字节 UTF-8 (中日韩等)
        else
            char_len = 4      -- 4字节 UTF-8 (emoji等)
        end
        
        -- 确保不会越界
        if byte_pos + char_len - 1 > len then
            break
        end
        
        byte_pos = byte_pos + char_len
        char_count = char_count + 1
    end
    
    if byte_pos <= len then
        return str:sub(1, byte_pos - 1) .. "..."
    else
        return str
    end
end

-- 更新调试面板显示
local function update_debug_panel()
    if not debug_panel_active then
        return
    end
    
    local raw_text = mp.get_property("sub-text") or ""
    local filtered_text = this.filter_bilingual_subtitle(raw_text)
    
    -- 将换行符替换为可见的标记
    local raw_display = raw_text:gsub("\n", " ⏎ ")
    local filtered_display = filtered_text:gsub("\n", " ⏎ ")
    
    -- UTF-8 安全截断（按字符数）
    local max_chars = 40
    raw_display = utf8_truncate(raw_display, max_chars)
    filtered_display = utf8_truncate(filtered_display, max_chars)
    
    local msg = string.format(
        "═══ 双语过滤调试面板 ═══\n【原始】%s\n【过滤】%s\n【状态】%s\n(Alt+d 关闭)",
        raw_display ~= "" and raw_display or "(空)",
        filtered_display ~= "" and filtered_display or "(空)",
        this.get_bilingual_filter_status()
    )
    -- 使用较长的显示时间，会被下一次更新覆盖
    mp.osd_message(msg, 9999)
end

-- 字幕变化时的回调
local function on_sub_text_change(name, value)
    if debug_panel_active then
        update_debug_panel()
    end
end

-- 切换调试面板
function this.debug_subtitle_filter()
    debug_panel_active = not debug_panel_active
    
    if debug_panel_active then
        -- 注册字幕变化监听（只注册一次）
        if not debug_observer_registered then
            mp.observe_property("sub-text", "string", on_sub_text_change)
            debug_observer_registered = true
        end
        -- 立即显示当前状态
        update_debug_panel()
    else
        -- 关闭面板，清除 OSD
        mp.osd_message("", 0)
    end
end

-- 获取双语过滤状态信息（用于菜单显示）
function this.get_bilingual_filter_status()
    if not filter_enabled then
        return "关闭"
    elseif subtitle_type == nil then
        return string.format("检测中 (单语:%d/双语:%d)", monolingual_streak, bilingual_streak)
    elseif subtitle_type == "monolingual" then
        return "纯日语"
    else
        local pos_str = jp_position == "top" and "上" or "下"
        return string.format("双语 (日语在%s)", pos_str)
    end
end

-- 从两行中提取日语行（根据位置或假名检测）
local function extract_jp_from_pair(line1, line2)
    local line1_is_jp = this.isJapanese(line1)
    local line2_is_jp = this.isJapanese(line2)
    
    -- 如果只有一行有假名，直接返回那行（最可靠）
    if line1_is_jp and not line2_is_jp then
        return line1
    elseif line2_is_jp and not line1_is_jp then
        return line2
    end
    
    -- 两行都有假名或都没有假名时，按位置返回
    if jp_position == "top" then
        return line1
    elseif jp_position == "bottom" then
        return line2
    else
        -- 无法区分，返回两行
        return line1 .. "\n" .. line2
    end
end

-- 只做过滤，不做检测（用于已经检测过的文本）
function this.filter_bilingual_subtitle(text)
    if text == nil or text == "" then
        return ""
    end
    
    if not filter_enabled then
        return text
    end
    
    if subtitle_type == "monolingual" then
        return text
    end
    
    local lines = {}
    for line in string.gmatch(text, "[^\n]+") do
        table.insert(lines, line)
    end
    
    local line_count = #lines
    if line_count == 0 then
        return text
    end
    
    if subtitle_type == "bilingual" then
        if line_count == 1 then
            -- 单行：如果有假名就是日语，否则是翻译文字，过滤掉
            if this.isJapanese(lines[1]) then
                return lines[1]
            else
                return ""
            end
        elseif line_count == 2 then
            return extract_jp_from_pair(lines[1], lines[2])
        elseif line_count == 3 then
            -- 3行：从中找出有假名的日语行
            local jp_lines = {}
            for _, line in ipairs(lines) do
                if this.isJapanese(line) then
                    table.insert(jp_lines, line)
                end
            end
            if #jp_lines > 0 then
                return table.concat(jp_lines, "\n")
            else
                -- 三行都没假名，无法区分，返回原文
                return text
            end
        elseif line_count == 4 then
            -- 4行通常是两个人的对话，各自带翻译
            -- 过滤后用全角空格分隔，表示不同说话人
            local jp1 = extract_jp_from_pair(lines[1], lines[2])
            local jp2 = extract_jp_from_pair(lines[3], lines[4])
            return jp1 .. "　" .. jp2
        end
    end
    
    -- 未锁定或超过4行：按假名检测
    local jp_lines = {}
    for _, line in ipairs(lines) do
        if this.isJapanese(line) then
            table.insert(jp_lines, line)
        end
    end
    if #jp_lines > 0 and #jp_lines < line_count then
        return table.concat(jp_lines, "\n")
    end
    
    return text
end

-- 检查是否为标注行（如 (男)、[音楽]、（効果音） 等）
local function is_annotation_line(line)
    -- 整行被括号包裹的情况
    if line:match("^%(.+%)$") then return true end      -- (xxx)
    if line:match("^（.+）$") then return true end      -- （xxx）
    if line:match("^%[.+%]$") then return true end      -- [xxx]
    if line:match("^［.+］$") then return true end      -- ［xxx］
    return false
end

-- 完整的检测+过滤（只在 Subtitle:now() 中调用）
function this.get_japanese_from_subtext(text)
    if text == nil or text == "" then
        return ""
    end
    
    -- 总开关关闭时，直接返回原文
    if not filter_enabled then
        return text
    end
    
    -- 已锁定，直接调用过滤函数
    if subtitle_type ~= nil then
        return this.filter_bilingual_subtitle(text)
    end
    
    -- 未锁定：先收集证据，再过滤
    local lines = {}
    for line in string.gmatch(text, "[^\n]+") do
        table.insert(lines, line)
    end
    
    local line_count = #lines
    if line_count == 0 then
        return text
    end
    
    -- 过滤掉标注行后再判断（仅用于证据收集）
    local effective_lines = {}
    for _, line in ipairs(lines) do
        if not is_annotation_line(line) then
            table.insert(effective_lines, line)
        end
    end
    local effective_count = #effective_lines
    
    local first_is_jp = effective_count >= 1 and this.isJapanese(effective_lines[1])
    local second_is_jp = effective_count >= 2 and this.isJapanese(effective_lines[2])
    
    -- 收集证据（基于有效行数）
    if effective_count == 1 and first_is_jp then
        -- 单行有假名 → 纯日语证据
        monolingual_streak = monolingual_streak + 1
    elseif effective_count == 2 then
        if first_is_jp and second_is_jp then
            -- 两行都有假名 → 纯日语证据
            monolingual_streak = monolingual_streak + 1
        elseif first_is_jp and not second_is_jp then
            -- 两行，第一行有假名第二行没有 → 双语证据（日语在上）
            bilingual_streak = bilingual_streak + 1
            jp_top_count = jp_top_count + 1
        elseif not first_is_jp and second_is_jp then
            -- 两行，第二行有假名第一行没有 → 双语证据（日语在下）
            bilingual_streak = bilingual_streak + 1
            jp_bottom_count = jp_bottom_count + 1
        end
        -- 两行都没假名：不计入证据
    end
    -- 有效行数为0、1行无假名、3行及以上：不计入证据
    
    -- 检查是否达到锁定条件
    if monolingual_streak >= LOCK_THRESHOLD then
        subtitle_type = "monolingual"
        mp.osd_message("检测到纯日语字幕", 1.5)
        return text
    elseif bilingual_streak >= LOCK_THRESHOLD then
        subtitle_type = "bilingual"
        -- 确定日语位置模式
        if jp_top_count > jp_bottom_count then
            jp_position = "top"
            mp.osd_message("检测到双语字幕 (日语在上)", 1.5)
        else
            jp_position = "bottom"
            mp.osd_message("检测到双语字幕 (日语在下)", 1.5)
        end
        return this.filter_bilingual_subtitle(text)
    end
    
    -- 未锁定时的返回逻辑：两行有效行时按假名返回，其他返回原文
    if effective_count == 2 then
        if first_is_jp and not second_is_jp then
            return effective_lines[1]
        elseif not first_is_jp and second_is_jp then
            return effective_lines[2]
        end
    end
    
    return text
end

-- 从两行中提取中文行（与 extract_jp_from_pair 对称）
local function extract_chinese_from_pair(line1, line2)
    local line1_is_jp = this.isJapanese(line1)
    local line2_is_jp = this.isJapanese(line2)

    -- 如果只有一行有假名，返回另一行（没假名的就是中文）
    if line1_is_jp and not line2_is_jp then
        return line2
    elseif line2_is_jp and not line1_is_jp then
        return line1
    end

    -- 两行都有假名或都没有假名时，按位置返回（日语对面的那行）
    if jp_position == "top" then
        return line2
    elseif jp_position == "bottom" then
        return line1
    else
        -- 无法区分，返回两行
        return line1 .. "\n" .. line2
    end
end

-- 从双语字幕中提取中文行（与 filter_bilingual_subtitle 对称）
function this.filter_chinese_subtitle(text)
    if text == nil or text == "" then
        return ""
    end

    if not filter_enabled then
        return ""
    end

    -- 纯日语字幕没有中文行
    if subtitle_type == "monolingual" then
        return ""
    end

    -- 未锁定时也无法提取
    if subtitle_type ~= "bilingual" then
        return ""
    end

    local lines = {}
    for line in string.gmatch(text, "[^\n]+") do
        table.insert(lines, line)
    end

    local line_count = #lines
    if line_count == 0 then
        return ""
    end

    if line_count == 1 then
        -- 单行：如果没有假名就是中文
        if not this.isJapanese(lines[1]) then
            return lines[1]
        else
            return ""
        end
    elseif line_count == 2 then
        return extract_chinese_from_pair(lines[1], lines[2])
    elseif line_count == 3 then
        -- 3行：提取没有假名的行
        local cn_lines = {}
        for _, line in ipairs(lines) do
            if not this.isJapanese(line) then
                table.insert(cn_lines, line)
            end
        end
        if #cn_lines > 0 then
            return table.concat(cn_lines, "\n")
        else
            return ""
        end
    elseif line_count == 4 then
        -- 4行通常是两个人的对话，各自带翻译
        local cn1 = extract_chinese_from_pair(lines[1], lines[2])
        local cn2 = extract_chinese_from_pair(lines[3], lines[4])
        return cn1 .. "　" .. cn2
    end

    -- 超过4行：提取没有假名的行
    local cn_lines = {}
    for _, line in ipairs(lines) do
        if not this.isJapanese(line) then
            table.insert(cn_lines, line)
        end
    end
    if #cn_lines > 0 and #cn_lines < line_count then
        return table.concat(cn_lines, "\n")
    end

    return ""
end

-- 完整的中文行提取（在 Subtitle:now() 中调用）
-- 依赖 get_japanese_from_subtext 先调用以完成检测
function this.get_chinese_from_subtext(text)
    if text == nil or text == "" then
        return ""
    end

    if not filter_enabled then
        return ""
    end

    return this.filter_chinese_subtitle(text)
end

-- 解析逗号分隔的多字段名，返回字段名数组
-- 例如 "Expression,Sentence" → {"Expression", "Sentence"}
-- 空字符串返回空数组
function this.parse_multi_fields(field_str)
    if this.is_empty(field_str) then
        return {}
    end
    local fields = {}
    for field in string.gmatch(field_str, "[^,]+") do
        field = field:match("^%s*(.-)%s*$")  -- trim
        if field ~= "" then
            table.insert(fields, field)
        end
    end
    return fields
end

-- 检查3字节UTF-8字符是否为假名
function this.isKana(byte1, byte2, byte3)
    -- 平假名范围: ぁ (U+3041) 到 み (U+307F)
    -- UTF-8: E3 81 81 - E3 81 BF, byte2=129, byte3=129-191
    if byte1 == 227 and byte2 == 129 and (byte3 >= 129 and byte3 <= 191) then
        return true
    end
    -- 平假名范围续: む (U+3080) 到 ゖ (U+3096)
    -- UTF-8: E3 82 80 - E3 82 96, byte2=130, byte3=128-150
    if byte1 == 227 and byte2 == 130 and (byte3 >= 128 and byte3 <= 150) then
        return true
    end
    -- 平假名迭代符号: ゝ (U+309D) 到 ゟ (U+309F)
    -- UTF-8: E3 82 9D - E3 82 9F, byte2=130, byte3=157-159
    if byte1 == 227 and byte2 == 130 and (byte3 >= 157 and byte3 <= 159) then
        return true
    end
    -- 片假名范围: ァ (U+30A1) 到 ン (U+30BF)
    -- UTF-8: E3 82 A1 - E3 82 BF, byte2=130, byte3=161-191
    if byte1 == 227 and byte2 == 130 and (byte3 >= 161 and byte3 <= 191) then
        return true
    end
    -- 片假名范围续: ヴ (U+30C0) 到 ヺ (U+30FA)
    -- UTF-8: E3 83 80 - E3 83 BA, byte2=131, byte3=128-186
    if byte1 == 227 and byte2 == 131 and (byte3 >= 128 and byte3 <= 186) then
        return true
    end
    return false
end

-- 检查字符串是否为日语（通过检测假名）
function this.isJapanese(str)
    if str == nil or str == "" then
        return false
    end
    local i = 1
    local len = #str
    while i <= len do
        local byte1 = string.byte(str, i)
        if byte1 >= 224 and byte1 <= 239 and i + 2 <= len then
            -- 3字节UTF-8字符
            local byte2 = string.byte(str, i + 1)
            local byte3 = string.byte(str, i + 2)
            if this.isKana(byte1, byte2, byte3) then
                return true
            end
            i = i + 3
        elseif byte1 >= 192 and byte1 <= 223 then
            i = i + 2  -- 2字节UTF-8
        elseif byte1 >= 240 then
            i = i + 4  -- 4字节UTF-8
        else
            i = i + 1  -- 1字节ASCII
        end
    end
    return false
end

return this

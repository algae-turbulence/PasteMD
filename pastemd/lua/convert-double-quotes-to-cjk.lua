-- 将 ASCII 直引号 " 在每个 Inline 列表内按出现顺序交替替换为
-- U+201C（左双引号）和 U+201D（右双引号），在 CJK 字体下即中文双引号。
--
-- 使用 Pandoc 的 Inlines 过滤器：每个 Inlines 列表（段落、标题、表格单元格等）
-- 开始时状态重置，不会跨段落泄漏。Code / RawInline / Math 是独立 Inline，
-- 我们只处理 t == "Str" 的节点，所以代码与原始 HTML/TeX 天然不被触碰。

local LEFT  = "\u{201C}"
local RIGHT = "\u{201D}"

local function swap_quotes(text, open)
  if not text:find('"', 1, true) then
    return text, open
  end
  local buf = {}
  for _, cp in utf8.codes(text) do
    local ch = utf8.char(cp)
    if ch == '"' then
      buf[#buf + 1] = open and LEFT or RIGHT
      open = not open
    else
      buf[#buf + 1] = ch
    end
  end
  return table.concat(buf), open
end

return {
  {
    Inlines = function(inlines)
      local open = true
      for _, el in ipairs(inlines) do
        if el.t == "Str" then
          local new_text
          new_text, open = swap_quotes(el.text, open)
          el.text = new_text
        end
      end
      return inlines
    end,
  },
}

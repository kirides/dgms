-- Mod "repel": an item for the bag that stops random encounters for a while. Numbers: data/mods/repel/mod.lua.
-- Kept in the save: left, the steps that are left; nil: none is at work. Battles of the story and of scripts come all the
-- same.
local T = require("src.lang").text

return function(add)
  local mod, content = add.mod, add.content

  local item = add.number("items", mod.item)
  local function left(state)
    local n = add.data(state).left
    return type(n) == "number" and n >= 1 and n or nil
  end

  add.item(mod.item, {
    category = "use",
    price = mod.price,
    sell = math.floor(mod.price / 2),
    targets = 0,
    deed = {
      ask = "mod.repel.ask",
      can = function(state) return not left(state), T("mod.repel.still") end,
      go = function(state)
        add.data(state).left = mod.steps
        return T("mod.repel.begins")
      end,
    },
  })

  -- Every shop that has things to use sells it, below its own ones
  for _, shop in pairs(content.shops or {}) do
    local out, sells = {}, false
    for i, id in ipairs(shop.items or {}) do
      out[i] = id
      sells = sells or content.items[id] ~= nil and content.items[id].category == "use"
    end
    if sells then
      out[#out + 1] = item
      add.set(shop, "items", out)
    end
  end

  add.hook("calm", function(state) return left(state) ~= nil end)
  add.hook("walk", function(state, _, field)
    local n = left(state)
    if not n then return false end
    add.data(state).left = n > 1 and n - 1 or nil
    if n <= 1 then field.toast = { text = T("mod.repel.over"), t = 5 } end
    return true
  end)
end

-- Mod "repel": an item for the bag that stops random encounters for a while. Numbers: data/mods/repel/mod.lua.
-- state.repel: the steps that are left, nil: none is at work. Battles of the story and of scripts come all the same.
local T = require("src.lang").text

return function(add)
  local mod, content = add.mod, add.content

  add.item(mod.item, {
    category = "use",
    price = mod.price,
    sell = math.floor(mod.price / 2),
    targets = 0,
    deed = {
      ask = "mod.repel.ask",
      can = function(state) return not state.repel, T("mod.repel.still") end,
      go = function(state)
        state.repel = mod.steps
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
      out[#out + 1] = mod.item
      add.set(shop, "items", out)
    end
  end

  add.hook("walk", function(state, _, field)
    if not state.repel then return false end
    state.repel = state.repel - 1
    if state.repel <= 0 then
      state.repel = nil
      field.toast = { text = T("mod.repel.over"), t = 5 }
    end
    return true
  end)
end

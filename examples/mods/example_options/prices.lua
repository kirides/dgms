local _, level = ... -- the mod comes first
return { snack = level == "steep" and 400 or 100 }

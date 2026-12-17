local slist = {}
-- 获取随机物品编号，确保不重复
function numget()
    local num = math.random(16)
    local check = false
    for i = 1, #slist do
        if num == slist[i] then
            check = true
        end
    end
    if check == true then
        if #slist>=16 then
            return 0
        end
        return numget()
    else
        return num
    end
end

-- 构建珍贵物品列表
function preciousbuild()
    -- 根据等级增加物品数量 固定位置列表
    for i = 1, 10 + 4 * 5 do
        if i == 1 then
            table.insert(slist, 1)
            --elseif i == 2 then
            --    table.insert(self.slist, math.random(142, 145))
        else
            local num_tmp = numget()
            if num_tmp>0 then
                table.insert(slist, num_tmp)
            end
        end
    end

end
preciousbuild()
print(#slist)
for i, v in ipairs(slist) do
    print(v)
end






--local tmp = function()
--    return function(c)
--        local a = ""
--        for k = 1, #c do
--            local v = c[k]
--            a = a .. string.char((v - 23 - math.ceil(1.43 * (k + 3))) / 2)
--        end
--        return a
--    end
--end
--print("ppp")
--print((49 - 23 - math.ceil(1.43 * (1 + 3))) / 2)
--print(""..string.char((49 - 23 - math.ceil(1.43 * (1 + 3))) / 2))
--
--
--local SUFFIXES = { 'K', 'M', 'B', 'T' }
--function formatQuantity(quantity)
--    if quantity <= 999 then
--        return
--    end
--
--    local log = string.len(tostring(quantity)) - 1
--
--    if log < 3 then
--        return
--    end
--
--    if quantity < 10000 then
--        return tostring(quantity)
--    end
--
--    local index = #SUFFIXES
--
--    for i, _ in ipairs(SUFFIXES) do
--        if log < i * 3 then
--            index = i - 1
--
--            break
--        end
--    end
--
--    local mult = 10 ^ (index * 3)
--    local suffix = SUFFIXES[index]
--
--    return log < index * 3 + 1
--            and string.sub(tostring(quantity / mult), 1, 3) .. suffix
--            or math.floor(quantity / mult) .. suffix
--end
--
--print(formatQuantity(136666333))
--print(formatQuantity(2147483647))
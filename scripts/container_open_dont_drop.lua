AddClassPostConstruct(
        "components/container",
        function(self)
            if GLOBAL.TheWorld == nil or not GLOBAL.TheWorld.ismastersim then
                return
            end
            self.inst:DoTaskInTime(
                    0,
                    function()
                        if self.inst:IsValid() and self.droponopen == true then
                            self.droponopen = false
                        end
                    end
            )
        end
)

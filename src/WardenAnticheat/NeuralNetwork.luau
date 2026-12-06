local NeuralNetwork = {}
NeuralNetwork.__index = NeuralNetwork

local Matrix = require(script.Parent.MetaMatrix.Matrix)
local HttpService = game:GetService('HttpService')

local function randomHeWeight(insize) 
    local x = math.sqrt(2 / insize)
    return ((math.random() + math.random() + math.random() - 1.5) * 1.15) * x
end

local function leakyRelu(z)
    if z > 0 then
        return z
    else
        return z * 0.01
    end
end

local function leakyReluDeriv(z)
    if z > 0 then
        return 1.0
    else
        return 0.01
    end
end

function NeuralNetwork.new(layerSizes, parallel)
    local self = setmetatable({}, NeuralNetwork)
    self.Layers = {}
    self.Parallel = parallel

    for i = 1, #layerSizes - 1 do
        local inSize = layerSizes[i]
        local outSize = layerSizes[i + 1]

        local weights = Matrix.new(inSize, outSize, self.Parallel, false)

        for r = 1, inSize do
            for c = 1, outSize do
                weights:Set(r, c, randomHeWeight(inSize))
            end
        end
        
        local biases = Matrix.new(1, outSize, false, true, 0, 0)
        local layerData = {
            Weights = weights,
            Biases = biases,
            LastInput = nil,
            LastZ = nil,
            LastA = nil
        }
        table.insert(self.Layers, layerData)

    end
    return self
end

function NeuralNetwork:Forward(inputMat, activeRows)
    local rows = activeRows or inputMat.Rows
    assert(rows >= 1 and rows <= inputMat.Rows, "Validation error in NeuralNetwork:Forward!")

    local currentInput

    if rows == inputMat.Rows then
        currentInput = inputMat:Clone()
    elseif rows < inputMat.Rows then
        local sliced =  Matrix.new(rows, inputMat.Columns, self.Parallel, false)
        buffer.copy(sliced.Data, 0, inputMat.Data, 0, rows * inputMat.Columns * 4)
        currentInput = sliced
    end

    for l_i = 1, #self.Layers do
        local layer = self.Layers[l_i]
        local outCols = layer.Weights.Columns
        layer.LastInput = currentInput
        local z_mat = currentInput:Multiply(layer.Weights)

        for r = 1, rows do
            for c = 1, outCols do
                local z_val = (z_mat:Get(r, c) :: number) + (layer.Biases:Get(1, c) :: number)
                z_mat:Set(r, c, z_val)
            end
        end
        local a_mat = Matrix.new(rows, outCols, false, false)
        		if l_i < #self.Layers then
			for r = 1, rows do
				for c = 1, outCols do
					local z_val = z_mat:Get(r, c) :: number
					a_mat:Set(r, c, leakyRelu(z_val))
				end
			end
		else
			for r = 1, rows do
				local max_val = -math.huge
				for c = 1, outCols do
					local z_val = z_mat:Get(r, c) :: number
					if z_val > max_val then
						max_val = z_val
					end
				end

				local sum_exp = 0
				for c = 1, outCols do
					local e = math.exp((z_mat:Get(r, c) :: number) - max_val)
					a_mat:Set(r, c, e)
					sum_exp += e
				end

				for c = 1, outCols do
					a_mat:Set(r, c, (a_mat:Get(r, c) :: number) / sum_exp)
				end
			end
		end

        layer.LastZ = z_mat
        layer.LastA = a_mat
        currentInput = a_mat
    end
    return currentInput
end

function NeuralNetwork:TrainBatch(inputMat, targMat, learninRate) 
    local batch_size = inputMat.Rows
    local preds = self:Forward(inputMat, batch_size)

    local tot_loss = 0
    local d_z = Matrix.new(batch_size, preds.Columns, false, false)

    for r = 1, batch_size do
        for c = 1, preds.Columns do 
            local p =  math.clamp(preds:Get(r, c) :: number, 1e-7, 1 - 1e-7)
            local t = targMat:Get(r, c) :: number 

            if t > 0.5 then
                tot_loss -= math.log(p)
            end
            d_z:Set(r, c, (p - t) / batch_size)
 
        end 
    end

    for l_i = #self.Layers, 1, -1 do
        local layer = self.Layers[l_i]
        local inp_t = layer.LastInput:Transpose()
        local d_w = inp_t:Multiply(d_z)

        local nextD_z = nil

        if l_i > 1 then 
            local weights_t = layer.Weights:Transpose()
            local dA_prev = d_z:Multiply(weights_t)

            local prev_z = self.Layers[l_i - 1].LastZ
            nextD_z = Matrix.new(batch_size, prev_z.Columns, false, false)

            for r = 1, batch_size do 
                for c = 1, prev_z.Columns do 
                    local z_val = prev_z:Get(r, c) :: number 

                    nextD_z:Set(r, c, (dA_prev:Get(r, c) :: number ) * leakyReluDeriv(z_val))
                end
            end 
        end 

        for r = 1, layer.Weights.Rows do 
            for c = 1, layer.Weights.Columns do 
                local grad = math.clamp(d_w:Get(r, c) :: number, -1.0, 1.0)
                layer.Weights:Set(r, c, (layer.Weights:Get(r, c) :: number) - learninRate * grad)
            end 
        end 

        for c = 1, layer.Biases.Columns do
            local bias_grad = 0
            for r = 1, batch_size do
                bias_grad += (d_z:Get(r, c) :: number)
            end
            bias_grad = math.clamp(bias_grad, -1.0, 1.0)
            layer.Biases:Set(1, c, (layer.Biases:Get(1, c) :: number) - learninRate * bias_grad)
        end

        d_z = nextD_z
    end
    return tot_loss / batch_size
end

function NeuralNetwork:ExportWeights()
    local dump = {}

    for l_i = 1, #self.Layers do
        local layer = self.Layers[l_i]
        local w_flat = {}
        local b_flat = {}

        for r = 1, layer.Weights.Rows do
            for c = 1, layer.Weights.Columns do
                local rounded = math.round((layer.Weights:Get(r, c) :: number) * 1e5) / 1e5
                table.insert(w_flat, rounded)
            end
        end

        for c = 1, layer.Biases.Columns do
            local rounded = math.round((layer.Biases:Get(1, c) :: number) * 1e5) / 1e5
            table.insert(b_flat, rounded)
        end

        dump[l_i] = { W = w_flat, B = b_flat }
    end

    return HttpService:JSONEncode(dump)
end


function NeuralNetwork:ImportWeights(jsonStr)
    if jsonStr == nil or jsonStr == "" then return end 

    local dump = HttpService:JSONDecode(jsonStr)

    for l_i = 1, #self.Layers do 
        local saved = dump[l_i]
        local layer = self.Layers[l_i]
        local idx = 1

        for r = 1, layer.Weights.Rows do 
            for c = 1, layer.Weights.Columns do 
                layer.Weights:Set(r, c, saved.W[idx])
                idx += 1
            end 
        end 

        for c = 1, layer.Biases.Columns do
            layer.Biases:Set(1, c, saved.B[c])
        end
    end 
end
return NeuralNetwork
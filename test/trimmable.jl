module FF_TestTrim

using TrimCheck
using FunctionFusion

@artifact A, B = Int
@provider P1(x::A)::B = x+1
@algorithm alg1(A)::B = [P1]

@artifact C, D = AbstractVector
@provider P2(x::C)::D = x .+ 1
@algorithm alg2(C)::D = [P2]

function test()
    TrimCheck.validate_function(:(alg1))

    TrimCheck.validate_function(:(alg2(Vector{Float64})))
end

end

FF_TestTrim.test()


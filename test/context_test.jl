
module Test_context
using Test, FunctionFusion
@testset "@context" begin
    @artifact A = Int
    @artifact B = String
    @artifact C = Float64

    FunctionFusion.@context Ctx = [A, B, C]
    ctx = Ctx()
    @test isnothing(ctx[A])
    @test isnothing(ctx[B])
    @test isnothing(ctx[C])

    ctx[A] = 4
    ctx[B] = "foo"

    @test something(ctx[A]) == 4
    @test something(ctx[B]) == "foo"
    @test isnothing(ctx[C])

    @test_throws ErrorException ctx[A] = 5
end

module Foo
using FunctionFusion
@artifact A = Int
@artifact B = String
end

@testset "@context with types from other modules" begin


    FunctionFusion.@context Ctx2 = [Foo.A, Foo.B]
    ctx = Ctx2()

    @test isnothing(ctx[Foo.A])

    ctx[Foo.A] = 4
    @test something(ctx[Foo.A]) == 4
end

@testset "Nested contexts" begin
    FunctionFusion.@context C1 = [A]
    FunctionFusion.@context C2 = [Foo.B, C1]

    ctx = C2()

    @test isnothing(ctx[Foo.B])
    @test isnothing(ctx[C1][A])

    ctx[C1][A] = 4
    @test something(ctx[C1][A]) == 4

    ctx[Foo.B] = "hello"
    @test something(ctx[Foo.B]) == "hello"
end

@artifact Ab = AbstractArray
@testset "Context with abstract types" begin
    FunctionFusion.@context C3 = [Ab]

    ctx = C3()

    ctx[Ab] = [1]
    @test something(ctx[Ab]) isa Vector{Int}
    @test ctx[Ab] isa Some{AbstractArray}

    ctx = C3()
    ctx[Ab] = [0.5 -0.5]
    @test something(ctx[Ab]) isa Matrix{Float64}
    @test ctx[Ab] isa Some{AbstractArray}
end

@testset "Context explicit specialization" begin
    FunctionFusion.@context C4 = [Ab]
    FunctionFusion.@context C5 = [C4, Ab]

    # explicit type
    ctx = C5(FunctionFusion.AssignContextValue(C4, Ab; type = Vector{Int32}))
    ctx[C4][Ab] = [1]
    ctx[Ab] = ["foo"]
    @test something(ctx[C4][Ab]) isa Vector{Int32}
    @test ctx[C4][Ab] isa Some{Vector{Int32}}
    @test ctx[Ab] isa Some{AbstractArray}
end

@testset "Context explicit assignments" begin
    FunctionFusion.@context C6 = [Ab]
    FunctionFusion.@context C7 = [A, Ab, C6]

    ctx = C7(
        FunctionFusion.AssignContextValue(C6, Ab; value = ["hi"]),
        FunctionFusion.AssignContextValue(A; value = 4),
        FunctionFusion.AssignContextValue(Ab; value = [1]),
    )

    @test something(ctx[A]) == 4
    @test something(ctx[Ab]) == [1]
    @test something(ctx[C6][Ab]) == ["hi"]

    @test ctx[A] isa Some{Int}
    @test ctx[Ab] isa Some{Vector{Int}}
    @test ctx[C6][Ab] isa Some{Vector{String}}
end

end

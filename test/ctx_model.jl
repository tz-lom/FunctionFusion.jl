struct ArtifactType end
struct Default end

struct AssignContextValue{A,T,V}
    value::V

    function AssignContextValue(path...; value = Default(), type = Default)
        if value isa Default && type==Default
            error("No assignment specified, looks like error")
        end
        a_type = FunctionFusion.artifact_type(path[end])
        if value isa Default
            # No value specialized, check type
            if type == Default || type == ArtifactType
                type = a_type
            else
                if !(type <: a_type)
                    error("Type specialization must adhere to Artifact requirement")
                end
            end
        else
            if !(value isa a_type)
                error("Value type is not matching Artifact type")
            end
            if type == Default
                type = typeof(value)
            elseif type == ArtifactType
                type = a_type
            else
                if !(type <: a_type)
                    error("Type specialization must adhere to Artifact requirement")
                end
            end

            if !(value isa type)
                error("Value type is not matching Specialized type")
            end
        end
        new{Tuple{path...},type,typeof(value)}(value)
    end
end

mutable struct C2{T1,T2} <: FunctionFusion.AbstractContext
    f1::Union{Nothing,Some{T1}}
    f2::Union{Nothing,Some{T2}}
    f3::Union{Nothing,Some{Int64}}

    # function C2(assignments::Tuple{Vararg{AssignContextValue}})

    #     T1 = AbstractArray
    #     T2 = AbstractArray

    #     f1 = nothing
    #     f2 = nothing
    #     f3 = nothing

    #     #@warn "C2" types values
    #     # @warn "T" typeof(assignments)

    #     # artifact_path(::AssignContextValue{A}) where {A} = A
    #     # all_keys = map(artifact_path, assignments)

    #     # if !allunique(all_keys)
    #     #     error("Artifact assignment is defined multiple times for same artifact")
    #     # end


    #     function parse_value(nmv::AssignContextValue{Apath,T}) where {Apath,T}
    #         if Apath == Tuple{A}
    #             f1 = Some(nmv.value)
    #             T1 = T
    #         elseif Apath == Tuple{C1,A}
    #             f2 = Some(nmv.value)
    #             T2 = T
    #         elseif Apath==Tuple{C1,B}
    #             f3 = Some(nmv.value)
    #         else
    #             @warn "donkey" nmv
    #             error("Unknown Artifact for value assignment")
    #         end
    #     end

    #     # function process_tuple(do_work, t::Tuple)
    #     #     do_work(t[1])
    #     #     process_tuple(do_work, Base.tail(t))
    #     # end

    #     # process_tuple(_, ::Tuple{}) = nothing

    #     # process_tuple(parse_value, assignments)


    #     # map(parse_value, assignments)
    #     for i in eachindex(assignments)
    #         parse_value(assignments[i])
    #     end





    #     # map(types) do (nm, t)
    #     #     if nm == A
    #     #         T1 = t
    #     #     elseif nm == (C1, A)
    #     #         T2 = t
    #     #     else
    #     #         error("Unknown Artifact for type definition")
    #     #     end
    #     # end

    #     # @warn "new" T1 T2 f1 f2 f3

    #     return new{T1,T2}(f1, f2, f3)

    # end
end

@generated function C2(assignments...)

    artifact_path(::Type{AssignContextValue{A,T,V}}) where {A,T,V} = A
    all_keys = map(artifact_path, assignments)

    if !allunique(all_keys)
        error("Artifact assignment is defined multiple times for same artifact")
    end

    T1 = AbstractArray
    T2 = AbstractArray

    f1 = nothing
    f2 = nothing
    f3 = nothing

    function parse_value(i, a::Type{AssignContextValue{Apath,T,V}}) where {Apath,T,V}
        if Apath == Tuple{A}
            f1 = :(Some(assignments[$i].value))
            T1 = T
        elseif Apath == Tuple{C1,A}
            f2 = :(Some(assignments[$i].value))
            T2 = T
        elseif Apath==Tuple{C1,B}
            f3 = :(Some(assignments[$i].value))
        else
            error("Unknown Artifact for value assignment")
        end
    end

    for (i, a) in enumerate(assignments)
        parse_value(i, a)
    end

    return quote
        return C2{$T1,$T2}($f1, $f2, $f3)
    end
end


function Base.keys(::Type{<:C2})
    return (A, C1)
end

begin
    (FunctionFusion).key(::C2, ::Type{A}) = begin
        :f1
    end
    (FunctionFusion).type(::C2{T1,T2}, ::Type{A}) where {T1,T2} = begin
        Some{T1}
    end
end
begin
    (FunctionFusion).key(
        ::C2,
        ::Type{FunctionFusion.ContextStack{FunctionFusion.ContextStack{C1},A}},
    ) = begin
        :f2
    end

    (FunctionFusion).type(
        ::C2{T1,T2},
        ::Type{FunctionFusion.ContextStack{FunctionFusion.ContextStack{C1},A}},
    ) where {T1,T2} = begin
        Some{T2}
    end
end
begin

    (FunctionFusion).key(
        ::C2,
        ::Type{FunctionFusion.ContextStack{FunctionFusion.ContextStack{C1},B}},
    ) = begin
        :f3
    end
    (FunctionFusion).type(
        ::C2{T1,T2},
        ::Type{FunctionFusion.ContextStack{FunctionFusion.ContextStack{C1},B}},
    ) where {T1,T2} = begin
        Some{Int64}
    end
end


#=

Base.convert(
    Core.fieldtype(
        Core.apply_type(
            Main.
            C2,
             φ ()::Union{Type{AbstractArray}, Type{Vector{Float64}}, Type{Vector{Int64}}},
             φ ()::Union{Type{AbstractArray}, Type{Vector{Float64}}, Type{Vector{Int64}}}
        )::Type{C2{_A, _B}} where {_A, _B},
        1)
    ::Type{<:Union{Nothing, Some{_A}} where _A}
    ,
     φ ()::Union{Nothing, Some{Vector{Float64}}, Some{Vector{Int64}}}
)::Any

=#
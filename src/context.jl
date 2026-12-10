struct Default end

struct AssignContextValue{A,T,V}
    value::V

    function AssignContextValue(path...; value = Default(), type = Default)
        if value isa Default && type==Default
            error("No assignment specified, looks like an error")
        end
        a_type = FunctionFusion.artifact_type(path[end])
        if value isa Default
            # No value specialized, check type
            if type == Default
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
            else
                if !(value isa type)
                    error("Value type is not matching requested type")
                end
            end
        end
        new{Tuple{path...},type,typeof(value)}(value)
    end
end

function check_unique(assignments)
    artifact_path(::Type{AssignContextValue{A,T,V}}) where {A,T,V} = A

    if !allunique(map(artifact_path, assignments))
        error("Artifact assignment is defined multiple times for same artifact")
    end
end


abstract type AbstractContext end

abstract type ContextStack{Prev,Curr} end

struct ContextPtr{Root,Stack}
    root::Root
end

Base.show(io::IO, ::MIME"text/plain", ::Type{ContextStack{Root}}) where {Root} =
    print(io, "[$Root]")

function Base.show(
    io::IO,
    type::MIME"text/plain",
    ::Type{ContextStack{Prev,Curr}},
) where {Prev,Curr}
    show(io, type, Prev)
    print(io, "[$Curr]")
end


function key end

function type end

# Redirect to the type based keys method
Base.keys(::T) where {T<:AbstractContext} = Base.keys(T)

Base.keys(::ContextPtr{Root,ContextStack{Parent,Child}}) where {Root,Parent,Child} =
    Base.keys(Child)
Base.keys(::ContextPtr{Root,ContextStack{Child}}) where {Root,Child} = Base.keys(Child)

function Base.getindex(c::C, ::Type{T}) where {C<:AbstractContext,T<:Artifact}
    return getfield(c, key(c, T))
end

function Base.getindex(c::C, ::Type{T}) where {C<:AbstractContext,T<:AbstractContext}
    return ContextPtr{C,ContextStack{T}}(c)
end

function Base.getindex(c::ContextPtr{Root,Prev}, ::Type{T}) where {Root,Prev,T<:Artifact}
    return getfield(c.root, key(c.root, ContextStack{Prev,T}))
end

function Base.getindex(
    c::ContextPtr{Root,Prev},
    ::Type{T},
) where {Root,Prev,T<:AbstractContext}
    return ContextPtr{Root,ContextStack{Prev,T}}(c.root)
end

function Base.getindex(
    c::ContextPtr{Root,Stack},
) where {Root,Parent,Child,Stack<:ContextStack{Parent,Child}}
    return getfield(c.root, key(c.root, Stack))
end

function Base.getindex(
    c::ContextPtr{Root,Stack},
) where {Root,Child,Stack<:ContextStack{Child}}
    return getfield(c.root, key(c.root, Child))
end


function Base.setindex!(c::C, v, ::Type{T}) where {C<:AbstractContext,T<:Artifact}
    if !isnothing(getfield(c, key(c, T)))
        error("Artifact is already set")
    end
    return setfield!(c, key(c, T), type(c, T)(v))
end

function Base.setindex!(
    c::ContextPtr{Root,Prev},
    v,
    ::Type{T},
) where {Root,Prev,T<:Artifact}
    if !isnothing(getfield(c.root, key(c.root, ContextStack{Prev,T})))
        error("Artifact is already set")
    end
    return setfield!(
        c.root,
        key(c.root, ContextStack{Prev,T}),
        type(c.root, ContextStack{Prev,T})(v),
    )
end


Base.haskey(::AbstractContext, _) = false

function define_context(context_name, artifacts...)
    # Each context shall define:
    # struct with fields
    # method `keys`
    # method `key`

    artifacts = filter(x -> x != (), artifacts)

    function enum_fields(x::Type{T}) where {T<:Artifact}
        return [(T,) => T]
    end

    function enum_fields(x::Type{T}, parents) where {T<:Artifact}
        return [(parents..., T) => T]
    end

    function enum_fields(context::Type{C}) where {C<:AbstractContext}
        return mapreduce((x) -> enum_fields(x, (C,)), append!, keys(context), init = [])
    end

    function enum_fields(context::Type{C}, parents) where {C<:AbstractContext}
        return mapreduce(
            (x) -> enum_fields(x, (parents..., C)),
            append!,
            keys(context),
            init = [],
        )
    end

    fields = mapreduce(enum_fields, append!, artifacts, init = [])
    names = [Symbol(:f, i) for i in eachindex(fields)] # each one get it's own name

    function determine_type(x)
        i, (_, artifact) = x

        if isabstracttype(artifact_type(artifact))
            Symbol(:T, i)
        else
            artifact_type(artifact)
        end
    end

    types = map(determine_type, enumerate(fields))
    template_types = filter(x -> isa(x, Symbol), types)
    fqn_context = if isempty(template_types)
        context_name
    else
        Expr(:curly, context_name, template_types...)
    end

    in_where(expr) =
        if isempty(template_types)
            expr
        else
            Expr(:where, expr, template_types...)
        end

    function stack(x)
        if length(x)==1
            if x[1] <: Artifact
                x[1]
            else
                ContextStack{x[1]}
            end
        else
            ContextStack{stack(x[1:(end-1)]),x[end]}
        end
    end
    #stack(prev, next...) = ContextStack{prev,stack(next...)}
    paths = [stack(path) for (path, _) in fields]



    fields_expr = map(eachindex(fields)) do i
        name = names[i]
        type = types[i]
        :($name::Union{Nothing,Some{$type}})
    end

    key_expr = map(eachindex(fields)) do i
        name = names[i]
        path = paths[i]
        type = types[i]

        type_call = Expr(
            :(=),
            in_where(
                Expr(
                    :call,
                    Expr(:(.), FunctionFusion, QuoteNode(:type)),
                    Expr(:(::), fqn_context),
                    Expr(:(::), Type{path}),
                ),
            ),
            Expr(:curly, :Some, type),
        )

        quote
            $FunctionFusion.key(::$context_name, ::Type{$path}) = $(QuoteNode(name))
            $type_call
        end
    end

    keys_expr = Expr(
        :(=),
        in_where(
            Expr(
                :call,
                Expr(:(.), Base, QuoteNode(:keys)),
                Expr(:(::), Expr(:curly, :Type, fqn_context)),
            ),
        ),
        Tuple([name for name in artifacts]),
    )



    function determine_cg_types(x)
        i, (_, artifact) = x

        if isabstracttype(artifact_type(artifact))
            Expr(:(=), types[i], artifact_type(artifact))
        else
            missing
        end
    end

    cg_types = collect(skipmissing(map(determine_cg_types, enumerate(fields))))
    cg_fiels = [:($name = nothing) for name in names]

    cg_constructor = Expr(
        :quote,
        Expr(
            :block,
            Expr(
                :return,
                Expr(
                    :call,
                    if isempty(template_types)
                        context_name
                    else
                        Expr(:curly, context_name, [Expr(:$, t) for t in template_types]...)
                    end,
                    [Expr(:$, n) for n in names]...,
                ),
            ),
        ),
    )

    function if_condition(enumerated_field)
        i, (path, artifact) = enumerated_field

        tpl = if isabstracttype(artifact_type(artifact))
            # template and value
            Expr(:(=), types[i], :T)
        else
            :()
        end

        :(
            if Path == Tuple{$(path...)}
                $(names[i]) = :(Some(assignments[$i].value))
                $tpl
                return nothing
            end
        )
    end

    cg_conditions = map(if_condition, enumerate(fields))

    context_generator = quote
        @generated function $context_name(assignments...)

            $check_unique(assignments)

            $(cg_types...)
            $(cg_fiels...)

            function parse_value(i, a::Type{$AssignContextValue{Path,T,V}}) where {Path,T,V}

                $(cg_conditions...)
                error("Unknown Artifact for value assignment")

            end

            for (i, a) in enumerate(assignments)
                parse_value(i, a)
            end

            return $cg_constructor
        end

    end


    return quote
        mutable struct $fqn_context <: $AbstractContext
            $(fields_expr...)
        end

        $context_generator

        $keys_expr
        $(key_expr...)

    end
end

"""
    @context name = [artifacts_or_contexts...]

Creates structure `name` which contains set of artifacts and contexts.
This structure implements single write, so it's elements can be stored only once.
Access to elements of the structure is done via index operator `[]` where key is the `Artifact` or `Context` types

Example:
```
@artifact A,B Int
@context Ctx = [A, B]

ctx = Ctx()
isnothing(ctx[A]) == true

ctx[A] = 1
isnothing(ctx[A]) == false
```

"""
macro context(expr)
    return @match expr begin
        Expr(:(=), [name, Expr(:vect, artifacts)]) => begin
            quote
                Base.eval(
                    $__module__,
                    $define_context($(QuoteNode(name)), $([esc(a) for a in artifacts]...)),
                )
            end
        end
        _ => throw(DomainError(expr, "Unsupported syntax"))
    end
end

function show_artifact(io, ptr, name, spaces)
    value = ptr[]
    if isnothing(value)
        println(io, "$spaces[ ] $name")
    else
        println(io, "$spaces[✔] $name => $(something(value))")
    end
end

stack_pop(::Type{ContextStack{Last}}) where {Last} = Last
stack_pop(::Type{ContextStack{Prev,Last}}) where {Prev,Last} = Last

function Base.show(
    io::IO,
    type::MIME"text/plain",
    ptr::ContextPtr{Root,ContextStack{Parent,A}},
) where {Root<:AbstractContext,Parent,A<:Artifact}
    spaces = get(io, :spaces, "")
    show_artifact(io, ptr, A, spaces)
end

function Base.show(
    io::IO,
    type::MIME"text/plain",
    ptr::ContextPtr{Root,ContextStack{A}},
) where {Root<:AbstractContext,A<:Artifact}
    spaces = get(io, :spaces, "")
    show_artifact(io, ptr, A, spaces)
end

function Base.show(
    io::IO,
    type::MIME"text/plain",
    ptr::ContextPtr{Root,Stack},
) where {Root,Stack<:ContextStack}
    spaces = get(io, :spaces, "")
    if spaces == ""
        print(io, "In context $Root")
        show(io, type, Stack)
        println(io)
        nio = IOContext(io, :spaces => "  ")
        for name in keys(ptr)
            show(nio, type, ContextPtr{Root,ContextStack{Stack,name}}(ptr.root))
        end
    else
        println(io, "$spaces[+] $(stack_pop(Stack))")
        nio = IOContext(io, :spaces => "$spaces    ")
        for name in keys(ptr)
            show(nio, type, ContextPtr{Root,ContextStack{Stack,name}}(ptr.root))
        end
    end
end

function Base.show(io::IO, type::MIME"text/plain", ctx::T) where {T<:AbstractContext}
    println(io, "Context $T")
    nio = IOContext(io, :spaces => "  ")
    for name in keys(ctx)
        show(nio, type, ContextPtr{T,ContextStack{name}}(ctx))
    end
end

function Base.propertynames(::AbstractContext, ::Bool)
    return ()
end

function Base.getproperty(::AbstractContext, ::Symbol)
    error("no properties in AbstractContext, use array indexing instead")
end

function Base.setproperty!(::AbstractContext, ::Symbol, ::Any)
    error("no properties in AbstractContext, use array indexing instead")
end

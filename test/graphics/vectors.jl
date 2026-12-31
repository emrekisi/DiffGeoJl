include("setup.jl")

# Plane figures as vector graphics. The checks read the files.
"The polylines of an SVG file with the colour `c`, as lists of points."
function polylines(svg, c)
    out = Vector{NTuple{2,Float64}}[]
    for m in eachmatch(r"<path [^>]*?stroke=\"rgb\(([\d.]+)%, ([\d.]+)%, ([\d.]+)%\)\"[^>]*? d=\"([^\"]*)\"", svg)
        all(k -> abs(parse(Float64, m[k]) * 2.55 - DG.rgb(c)[k]) < 0.6, 1:3) || continue
        for piece in split(m[4], 'M'; keepempty=false)
            xs = [parse(Float64, x.match) for x in eachmatch(r"-?[\d.]+", replace(piece, r"C[^LCZ]*" => ""))]
            push!(out, [(xs[k], xs[k+1]) for k in 1:2:length(xs)-1])
        end
    end
    filter(l -> length(l) > 1, out)
end
vector_file(name, f; options...) = read(save_figure(joinpath(FOLDER, name), f; options...), String)
cubic() = (p = curve([t, t^3], :t => line); sample_grid(p, frenet_frame(p), :t => part(-1, 1); nodes=80))
everything() = side_by_side(plane_figure(path_layer(cubic(); label="cubic"), frame_layers(cubic(), (:T, :N); every=20)),
    plane_figure(path_layer(cubic(); color=:curvature)), plane_figure(path_layer(cubic(), :torsion)))

@testset "SVG and PDF" begin
    svg = vector_file("all.svg", everything())
    @test occursin("viewBox=\"0 0 1560 640\"", svg) && occursin("width=\"1560\" height=\"640\"", svg) && count("<path", svg) > 100 && !occursin("<image", svg) && !occursin("data:", svg)
    pdf = read(save_figure(joinpath(FOLDER, "all.pdf"), everything()))
    @test String(pdf[1:5]) == "%PDF-" && !occursin("/Image", String(copy(pdf))) && length(pdf) > 10_000
    d = TOML.parsefile(joinpath(FOLDER, "all.pdf.toml"))
    @test d["image"]["points_per_unit"] == 0.75 && !d["image"]["depth_test"] && startswith(d["image"]["backend"], "CairoMakie") && length(d["panels"]) == 3
    @test save_figure(joinpath(FOLDER, "all.png"), everything(); scale=2) |> png_size == (3120, 1280)
end

@testset "a gap in the file" begin
    # The two pieces end where the samples on both sides of the hole lie. Cairo merges points on a straight line.
    for nodes in (40, 41)
        g = sample_grid(curve([t, t / t, 0], :t => open_interval(-1, 1)); nodes); pieces = sort(polylines(vector_file("gap.svg", plane_figure(path_layer(g))), DG.SERIES[1]); by=first)
        xs = sort([x[1] for x in skipmissing(g[:X].values)]); ends = [xs[1], maximum(filter(<(0), xs)), minimum(filter(>(0), xs)), xs[end]]
        @test length(pieces) == 2
        seen = [l[k][1] for l in pieces for k in (1, length(l))]; unit = (seen[4] - seen[1]) / (ends[4] - ends[1])
        @test maximum(abs, seen .- seen[1] .- unit .* (ends .- ends[1])) < 1e-3
    end
    # The curve through the inflection has no gap, and its torsion has one.
    # A line whose colour can be almost white has a border along its whole length.
    @test length(argmax(length, polylines(vector_file("c.svg", plane_figure(path_layer(cubic(); color=:curvature))), "#8b9299"))) > 70
    parts(l) = length(filter(l -> length(l) > 1, polylines(vector_file("c.svg", plane_figure(l)), DG.SERIES[1])))
    @test parts(path_layer(cubic())) == 1 && parts(path_layer(cubic(), :torsion)) == 2 && parts(path_layer(cubic(), :curvature)) == 1
end

@testset "equal units on both axes" begin
    circle = polylines(vector_file("circle.svg", plane_figure(path_layer(sample_grid(curve([3cos(t), 3sin(t)], :t => part(0, 2PI)); nodes=101)))), DG.SERIES[1])
    points = argmax(length, circle); width_, height_ = (maximum(x -> x[d], points) - minimum(x -> x[d], points) for d in 1:2)
    @test length(points) > 90 && width_ > 200 && isapprox(width_, height_; rtol=2e-3)
end

@testset "far from zero, tiny and huge" begin
    # The file has the same lines at every place and in every size.
    place(o, f) = argmax(length, polylines(vector_file("far.svg", plane_figure(path_layer(sample_grid(curve([o + f * t, o + f * t^3], :t => part(-1, 1)); nodes=30)))), DG.SERIES[1]))
    near = place(num(0), num(1)); @test length(near) == 30
    for (o, f) in ((num(10)^6, num(1)), (num(10)^11, num(1)), (num(0), 1 / num(10)^30), (num(0), num(10)^30))
        far = place(o, f); @test length(far) == 30 && maximum(maximum(abs, a_ .- b_) for (a_, b_) in zip(near .|> x -> x .- near[1], far .|> x -> x .- far[1])) < 0.02
    end
end

@testset "a map of the parameters" begin
    p = saddle(); g = sample_grid(p, :H => mean_curvature(p), :u => part(-1, 1), :v => part(-1, 1); nodes=(9, 9)); l = patch_layer(g; color=:H, over=:parameters)
    svg = vector_file("map.svg", plane_figure(l)); fills = [round.(Int, 2.55 .* parse.(Float64, (m[1], m[2], m[3]))) for m in eachmatch(r"<path [^>]*?fill=\"rgb\(([\d.]+)%, ([\d.]+)%, ([\d.]+)%\)\"", svg)]
    @test all(l.cells) do c_                                             # each cell has the colour of its mean value
        x = DG.rgb(color_at(l.scale, sum(l.values[k] for k in c_) / 4)); any(y -> maximum(abs, x .- y) <= 1, fills)
    end
end

@testset "a plane figure without CairoMakie" begin
    path = joinpath(FOLDER, "gl.png"); image = DG.write_image(Val(:GLMakie), path, plane_figure(path_layer(cubic())), 2)
    @test png_size(path) == (1520, 1120) && startswith(image["backend"], "GLMakie") && count(c_ -> c_[3] > 200 && c_[1] < 60, pixels(path)) > 1000
end

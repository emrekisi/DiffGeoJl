# Shared by the tests that draw.
include("../surface_setup.jl")
import GLMakie, CairoMakie
using TOML
const Makie = GLMakie.Makie

const FOLDER = mktempdir()
part(a, b) = closed_interval(a, b)
message(f) = try f(); "no error" catch e; e isa ProblemError ? e.msg : rethrow() end
"Red, green and blue of every pixel, each from 0 to 255. The first index counts from the top."
pixels(path) = map(c -> round.(Int, 255 .* (Makie.red(c), Makie.green(c), Makie.blue(c))), Makie.FileIO.load(path))
function drawn(f; name="figure.png", options...)
    path = joinpath(FOLDER, name); save_figure(path, f; options...); pixels(path)
end
axes3(figure) = only(filter(b -> b isa Makie.Axis3, figure.content))
"The pixels inside the axes of a drawn figure with one view in space, without legend, caption and numbers."
function inside(figure::Makie.Figure; scale=2)
    path = joinpath(FOLDER, "inside.png"); Makie.save(path, figure; backend=GLMakie, px_per_unit=scale); a = pixels(path)
    box = axes3(figure).scene.viewport[]; (x, y), (w, h) = minimum(box), Makie.widths(box); n = size(a, 1)
    a[n-scale*(y+h)+1:n-scale*y, scale*x+1:scale*(x+w)]
end
inside(f::FigureDescription; options...) = inside(draw_figure(f); options...)
"""
The same drawn figure with and without its surface. Only the visibility of the mesh changes, so
that the axes, the camera and the layout stay as they are.
"""
function with_and_without_surface(f)
    figure = draw_figure(f); mesh = only(filter(x -> x isa Makie.Mesh, axes3(figure).scene.plots)); whole = inside(figure)
    mesh.visible = false; bare = inside(figure); mesh.visible = true
    whole, bare
end
"Width and height from the header of a PNG file."
png_size(path) = (b = read(path); Tuple(Int(ntoh(reinterpret(UInt32, b[k:k+3])[1])) for k in (17, 21)))
"The number of pixels in a mask, and its extent in rows and columns."
extent(mask) = (k = findall(mask); isempty(k) ? (0, 0) : Tuple(maximum(I -> I[d], k) - minimum(I -> I[d], k) + 1 for d in 1:2))
# Light and shade change the brightness of a surface and of an arrow, but not which of the three numbers dominate.
strong(k) = c -> c[k] > 90 && all(j -> j == k || c[j] < 0.45 * c[k], 1:3)
const RED, GREEN, BLUE = "#ff0000", "#00ff00", "#0000ff"
segment(x, options...; color) = path_layer(sample_grid(curve(x, :t => part(0, 1)); nodes=11); color, marks=false, options...)

# Images of figures in space and windows on the desktop. GLMakie draws with a depth test.
module DiffGeoJlGLMakieExt

import DiffGeoJl, GLMakie
using DiffGeoJl: FigureDescription
const Makie = GLMakie.Makie

DiffGeoJl.loaded(::Val{:GLMakie}) = true
image_data(f, scale, format, extra...) = Dict{String,Any}("format" => format, "size" => collect(f.size), "Makie" => string(pkgversion(Makie)), extra...)

"Draw into a hidden buffer. No window opens."
function DiffGeoJl.write_image(::Val{:GLMakie}, path, f::FigureDescription, scale)
    Makie.save(path, DiffGeoJl.render(f); backend=GLMakie, px_per_unit=scale)
    image_data(f, scale, "png", "pixels_per_unit" => Float64(scale), "backend" => "GLMakie $(pkgversion(GLMakie))", "depth_test" => true)
end
function DiffGeoJl.open_window(f::FigureDescription; visible::Bool=true)
    GLMakie.activate!()                                             # pointing works for the active backend only
    fig = DiffGeoJl.render(f; moving=true)
    inspector = Makie.DataInspector(fig; fontsize=13, backgroundcolor="#ffffff", textcolor=DiffGeoJl.INK)
    inspector.attributes.enable_indicators[] = false                # no box around a whole surface
    screen = GLMakie.Screen(; visible, title=isempty(f.title) ? "DiffGeoJl" : DiffGeoJl.plain(f.title), focus_on_show=true)
    display(screen, fig)
    screen
end

end

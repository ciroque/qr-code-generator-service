//! SVG to PNG for `QrCodeGenSvc.Render.Png`, with resvg.
//!
//! Both NIFs run on dirty CPU schedulers. A large render takes hundreds of
//! milliseconds, and a NIF on a normal scheduler can't be preempted, so it
//! would hold that scheduler, and every process queued on it, until done.

use std::sync::Arc;

use resvg::{tiny_skia, usvg};
use rustler::{Binary, Env, NewBinary, Resource, ResourceArc};
use usvg::fontdb;

/// A font database, built once and shared by every render.
struct Fonts(Arc<fontdb::Database>);

// Nothing changes a database once it is loaded, so a panic can't leave one
// half-updated: it is safe to hold across rustler's catch_unwind.
impl std::panic::RefUnwindSafe for Fonts {}

#[rustler::resource_impl]
impl Resource for Fonts {}

/// Loads `files` into a font database. `fallback` stands in for every
/// generic family (serif, sans-serif, and so on).
#[rustler::nif(schedule = "DirtyCpu")]
fn load_fonts(files: Vec<String>, fallback: String) -> Result<ResourceArc<Fonts>, String> {
    let mut db = fontdb::Database::new();

    for file in &files {
        db.load_font_file(file)
            .map_err(|e| format!("can't load font {}: {}", file, e))?;
    }

    db.set_serif_family(&fallback);
    db.set_sans_serif_family(&fallback);
    db.set_cursive_family(&fallback);
    db.set_fantasy_family(&fallback);
    db.set_monospace_family(&fallback);

    Ok(ResourceArc::new(Fonts(Arc::new(db))))
}

/// Renders `svg` at its own size, on a transparent background.
#[rustler::nif(schedule = "DirtyCpu")]
fn render<'a>(
    env: Env<'a>,
    svg: Binary<'a>,
    fonts: ResourceArc<Fonts>,
    resources_dir: String,
) -> Result<Binary<'a>, String> {
    let text = std::str::from_utf8(svg.as_slice()).map_err(|e| e.to_string())?;

    // The same settings the `resvg` hex package rendered with, so output is
    // unchanged; except DTDs, which our SVG never has and which only open
    // the door to entity tricks.
    let options = usvg::Options {
        resources_dir: Some(resources_dir.into()),
        dpi: 96.0,
        font_family: "Times New Roman".to_string(),
        font_size: 12.0,
        languages: vec!["en".to_string()],
        shape_rendering: usvg::ShapeRendering::GeometricPrecision,
        text_rendering: usvg::TextRendering::OptimizeLegibility,
        image_rendering: usvg::ImageRendering::OptimizeQuality,
        fontdb: fonts.0.clone(),
        ..Default::default()
    };

    let xml = usvg::roxmltree::Document::parse_with_options(
        text,
        usvg::roxmltree::ParsingOptions {
            allow_dtd: false,
            ..Default::default()
        },
    )
    .map_err(|e| e.to_string())?;

    let tree = usvg::Tree::from_xmltree(&xml, &options).map_err(|e| e.to_string())?;
    let size = tree.size().to_int_size();

    let mut pixmap = tiny_skia::Pixmap::new(size.width(), size.height())
        .ok_or_else(|| "target size is zero".to_string())?;

    resvg::render(&tree, tiny_skia::Transform::default(), &mut pixmap.as_mut());

    let png = pixmap.encode_png().map_err(|e| e.to_string())?;
    let mut out = NewBinary::new(env, png.len());
    out.as_mut_slice().copy_from_slice(&png);
    Ok(out.into())
}

rustler::init!("Elixir.QrCodeGenSvc.Render.Png.Native");

require "./spec_helper"

private def canvas(w : Int32, h : Int32, px = PNGGIF::Pixel.new(0, 0, 0, 0)) : PNGGIF::Bitmap
  PNGGIF::Bitmap.new(h) { Array(PNGGIF::Pixel).new(w, px) }
end

# The bitmap's covered pixels, one string per row.
private def shape(bmp : PNGGIF::Bitmap) : Array(String)
  bmp.map(&.join { |px| px.a > 0 ? '#' : '.' })
end

private def alphas(bmp : PNGGIF::Bitmap) : Array(Int32)
  bmp.flat_map(&.map(&.a)).uniq!.sort!
end

describe PNGGIF::Painter do
  it "draws flat ellipses out to their full horizontal radius" do
    { {20, 1}, {20, 2}, {1, 20}, {8, 1} }.each do |(a, b)|
      bmp = canvas 50, 50
      PNGGIF::Painter.new(bmp).draw_ellipse 25, 25, a, b
      rows = shape bmp
      rows[25][25 - a].should eq '#'
      rows[25][25 + a].should eq '#'
      rows[25 - b][25].should eq '#'
      rows[25 + b][25].should eq '#'
      rows[25].count('#').should eq 2 if b > 1 && a == 1
    end
  end

  it "skips a rectangle with a non-finite size" do
    bmp = canvas 6, 2
    PNGGIF::Painter.new(bmp).fill_rect 3, 0, Float64::INFINITY, 1
    alphas(bmp).should eq [0]
  end

  describe "#fill_ring" do
    ring = ->(ri : Float64, start : Float64, sweep : Float64, step : Float64) do
      bmp = canvas 21, 21
      PNGGIF::Painter.new(bmp).fill_ring 10, 10, ri, 8.0, start, sweep, step
      shape bmp
    end

    it "terminates on huge radii, angles and tiny steps" do
      full = ring.call(0.0, 0.0, 360.0, 0.7)
      ring.call(-1e300, 0.0, 360.0, 0.7).should eq full
      ring.call(0.0, 0.0, 1e300, 0.7).should eq full
      ring.call(0.0, 0.0, 360.0, 1e-300).size.should eq 21
      ring.call(4.0, 1e17, 360.0, 0.7).size.should eq 21
    end

    it "sweeps counter-clockwise for a negative angle" do
      ring.call(4.0, 90.0, -90.0, 0.7).should eq ring.call(4.0, 0.0, 90.0, 0.7)
    end
  end

  describe "with a translucent pen" do
    it "keeps the pen's color on a transparent pixel and blends over an opaque one" do
      bmp = [[PNGGIF::Pixel.new(0, 0, 0, 0), PNGGIF::Pixel.new(0, 0, 200)]]
      p = PNGGIF::Painter.new(bmp)
      p.pen = 0xff0000
      p.pen_alpha = 128_u8
      p.draw_line 0, 0, 1, 0
      bmp.should eq [[PNGGIF::Pixel.new(255, 0, 0, 128), PNGGIF::Pixel.new(128, 0, 100)]]
      p.draw_point 0, 0
      bmp[0][0].should eq PNGGIF::Pixel.new(255, 0, 0, 192)
    end

    it "covers every pixel of a shape once" do
      {
        "rect"     => ->(p : PNGGIF::Painter) { p.draw_rect 3, 3, 10, 8 },
        "flat"     => ->(p : PNGGIF::Painter) { p.draw_rect 3, 3, 10, 0 },
        "point"    => ->(p : PNGGIF::Painter) { p.draw_rect 3, 3, 0, 0 },
        "polyline" => ->(p : PNGGIF::Painter) { p.draw_polyline [{2.0, 2.0}, {9.0, 5.0}, {9.0, 5.0}, {15.0, 1.0}] },
        "ellipse"  => ->(p : PNGGIF::Painter) { p.draw_ellipse 12, 12, 9, 6 },
        "thin"     => ->(p : PNGGIF::Painter) { p.draw_ellipse 12, 12, 11, 1 },
        "ring"     => ->(p : PNGGIF::Painter) { p.fill_ring 12, 12, 0, 9 },
      }.each do |name, draw|
        solid = canvas 25, 25
        draw.call PNGGIF::Painter.new(solid)
        bmp = canvas 25, 25
        p = PNGGIF::Painter.new(bmp)
        p.pen_alpha = 100_u8
        draw.call p
        {name, alphas(bmp)}.should eq({name, [0, 100]})
        shape(bmp).should eq shape(solid)
      end
    end
  end
end

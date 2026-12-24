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
end

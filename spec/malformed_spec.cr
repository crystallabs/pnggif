require "./spec_helper"

# Malformed or unusual files, built by patching or assembling small ones.

# A PNG made of raw chunk payloads. The decoder does not check CRCs, so they
# are written as zero.
private def png_of(*chunks : Tuple(String, Bytes)) : Bytes
  io = IO::Memory.new
  io.write PNGGIF::PNG_SIGNATURE.to_slice
  chunks.each do |(type, data)|
    io.write_bytes data.size.to_u32, IO::ByteFormat::BigEndian
    io << type
    io.write data
    io.write_bytes 0_u32, IO::ByteFormat::BigEndian
  end
  io.to_slice
end

private def ihdr(w : Int, h : Int, depth = 8, color_type = 0) : Bytes
  Bytes[0, 0, 0, w, 0, 0, 0, h, depth, color_type, 0, 0, 0]
end

private def zlib(raw : Bytes) : Bytes
  io = IO::Memory.new
  Compress::Zlib::Writer.open(io, &.write(raw))
  io.to_slice
end

describe "malformed PNG" do
  it "rejects zero dimensions" do
    { {0, 1}, {1, 0} }.each do |(w, h)|
      expect_raises(Exception, /invalid dimensions/) do
        PNGGIF::PNG.new(png_of({"IHDR", ihdr(w, h)}, {"IDAT", zlib(Bytes[0, 0])}))
      end
    end
  end

  it "clamps acTL counts that do not fit Int32" do
    png = PNGGIF::PNG.new(png_of({"IHDR", ihdr(1, 1)}, {"acTL", Bytes.new(8, 0xff_u8)}, {"IDAT", zlib(Bytes[0, 7])}))
    png.num_plays.should eq Int32::MAX
    png.bmp[0][0].r.should eq 7
  end

  it "rejects a file without IHDR" do
    expect_raises(Exception, /missing IHDR/) do
      PNGGIF::PNG.new(png_of({"IDAT", zlib(Bytes[0, 0])}))
    end
  end
end

# `TRANSPARENT_GIF` with its logical screen and image sizes replaced and, if
# given, other LZW data (one sub-block, minimum code size 2).
private def gif_of(screen : Tuple(Int32, Int32), image : Tuple(Int32, Int32), lzw : Bytes? = nil) : Bytes
  gif = TRANSPARENT_GIF.dup
  gif[6], gif[8], gif[32], gif[34] = {screen[0], screen[1], image[0], image[1]}.map(&.to_u8)
  return gif unless lzw
  io = IO::Memory.new
  io.write gif[0, 38]
  io.write_byte lzw.size.to_u8
  io.write lzw
  io.write Bytes[0, 0x3b]
  io.to_slice
end

describe "malformed GIF" do
  it "stops at the frame size even when one code covers the whole image" do
    # 3-bit codes: Clear, then literal 1 followed by more data than one pixel.
    image = PNGGIF::GIF.new(gif_of({1, 1}, {1, 1}, Bytes[0b10_001_100, 0xff, 0xff, 0xff])).images.first
    image.bmp.should eq [[PNGGIF::Pixel.new(255, 255, 255)]]
  end

  it "leaves pixels a short stream does not reach transparent" do
    image = PNGGIF::GIF.new(gif_of({2, 2}, {2, 2}, Bytes[0b00_001_100])).images.first
    image.bmp.map(&.map(&.a)).should eq [[255, 0], [0, 0]]
  end

  it "takes a zero logical screen size from the image" do
    png = PNGGIF::PNG.new(gif_of({0, 0}, {3, 2}))
    {png.width, png.height, png.canvas_width, png.canvas_height}.should eq({3, 2, 3, 2})
    png.bmp.map(&.size).should eq [3, 3]
    expect_raises(Exception, /pixel limit/) { PNGGIF::PNG.new(gif_of({0, 1}, {3, 2}), max_pixels: 2) }
  end

  it "ignores an image without pixels" do
    expect_raises(Exception, /no image data/) { PNGGIF::PNG.new(gif_of({1, 1}, {0, 1})) }
  end
end

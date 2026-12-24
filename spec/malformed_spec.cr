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

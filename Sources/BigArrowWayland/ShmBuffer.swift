import BigArrowCore
import CWayland
import Foundation

/// One premultiplied ARGB8888 pixel buffer in anonymous shared memory: mapped here for cairo to
/// draw into, and handed to the compositor as a wl_buffer.
@MainActor
final class ShmBuffer {
    let buffer: OpaquePointer
    let pixels: UnsafeMutableRawPointer
    let width: Int
    let height: Int
    private let byteCount: Int

    init(shm: OpaquePointer, width: Int, height: Int) throws {
        self.width = width
        self.height = height
        let stride = width * 4
        byteCount = stride * height
        let file = cwayland_anonymous_file(byteCount)
        guard file >= 0 else {
            throw BigArrowError.unresolvable("cannot create shared memory for the overlay: \(String(cString: strerror(errno)))")
        }
        defer { close(file) }
        let mapped = mmap(nil, byteCount, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0)
        guard let mapped, mapped != UnsafeMutableRawPointer(bitPattern: -1) else {
            throw BigArrowError.unresolvable("cannot map the overlay's shared memory: \(String(cString: strerror(errno)))")
        }
        pixels = mapped
        let pool = wl_shm_create_pool(shm, file, Int32(byteCount))
        defer { wl_shm_pool_destroy(pool) }
        guard let buffer = wl_shm_pool_create_buffer(pool, 0, Int32(width), Int32(height), Int32(stride),
                                                     WL_SHM_FORMAT_ARGB8888.rawValue) else {
            munmap(mapped, byteCount)
            throw BigArrowError.unresolvable("the compositor refused a \(width)x\(height) overlay buffer")
        }
        self.buffer = buffer
    }

    /// Frees the buffer and the memory; the compositor keeps its copy until the surface changes.
    func destroy() {
        wl_buffer_destroy(buffer)
        munmap(pixels, byteCount)
    }
}

const { randomUUID } = require('node:crypto');

class LoiKhoLuuTru extends Error {
  constructor(statusCode, message) {
    super(message);
    this.statusCode = statusCode;
  }
}

class KhoLuuTruTaiXe {
  constructor({
    url = process.env.SUPABASE_URL,
    serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY,
    bucket = process.env.SUPABASE_TAI_XE_BUCKET || 'ho-so-tai-xe',
    pathPrefix = 'tai-xe',
    tenHoSo = 'tài xế',
    fetchImpl = globalThis.fetch,
  } = {}) {
    this.url = typeof url === 'string' ? url.replace(/\/+$/, '') : '';
    this.serviceRoleKey = serviceRoleKey || '';
    this.bucket = bucket;
    this.pathPrefix = pathPrefix;
    this.tenHoSo = tenHoSo;
    this.fetch = fetchImpl;
  }

  get daCauHinh() {
    return Boolean(this.url && this.serviceRoleKey && this.fetch);
  }

  _headers(headers = {}) {
    if (!this.daCauHinh) {
      throw new LoiKhoLuuTru(
        503,
        `Kho lưu trữ hồ sơ ${this.tenHoSo} chưa được cấu hình trên máy chủ.`,
      );
    }
    return {
      Authorization: `Bearer ${this.serviceRoleKey}`,
      apikey: this.serviceRoleKey,
      ...headers,
    };
  }

  async _goi(duongDan, options = {}) {
    const headers = this._headers(options.headers);
    let response;
    try {
      response = await this.fetch(`${this.url}/storage/v1${duongDan}`, {
        ...options,
        headers,
        signal: AbortSignal.timeout(15000),
      });
    } catch (_) {
      throw new LoiKhoLuuTru(502, 'Không thể kết nối kho tài liệu.');
    }
    return response;
  }

  async damBaoBucketRiengTu() {
    const response = await this._goi('/bucket', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: this.bucket,
        public: false,
        file_size_limit: 5 * 1024 * 1024,
        allowed_mime_types: ['image/jpeg', 'image/png', 'image/webp'],
      }),
    });
    if (response.ok) return;
    if (response.status !== 409) {
      throw new LoiKhoLuuTru(502, 'Không thể khởi tạo bucket tài liệu riêng tư.');
    }

    const hienTai = await this._goi(`/bucket/${encodeURIComponent(this.bucket)}`);
    if (!hienTai.ok) {
      throw new LoiKhoLuuTru(502, `Không thể kiểm tra bucket hồ sơ ${this.tenHoSo}.`);
    }
    const thongTin = await hienTai.json().catch(() => null);
    if (thongTin?.public !== false) {
      throw new LoiKhoLuuTru(
        503,
        `Bucket hồ sơ ${this.tenHoSo} hiện không ở chế độ riêng tư.`,
      );
    }
  }

  async taiLen({ taiXeId, loai, noiDung, mimeType }) {
    return this._taiLen({ nhanVienId: taiXeId, loai, noiDung, mimeType });
  }

  async taiLenBaoMau({ baoMauId, loai, noiDung, mimeType }) {
    return this._taiLen({ nhanVienId: baoMauId, loai, noiDung, mimeType });
  }

  async _taiLen({ nhanVienId, loai, noiDung, mimeType }) {
    const phanMoRong = {
      'image/jpeg': 'jpg',
      'image/png': 'png',
      'image/webp': 'webp',
    }[mimeType];
    if (!phanMoRong || !Buffer.isBuffer(noiDung) || noiDung.length === 0) {
      throw new LoiKhoLuuTru(400, 'Tệp ảnh không hợp lệ.');
    }
    if (noiDung.length > 5 * 1024 * 1024) {
      throw new LoiKhoLuuTru(413, 'Ảnh vượt quá giới hạn 5 MB.');
    }

    const path = `${this.pathPrefix}/${nhanVienId}/${loai}/${randomUUID()}.${phanMoRong}`;
    const response = await this._goi(
      `/object/${encodeURIComponent(this.bucket)}/${path}`,
      {
        method: 'POST',
        headers: {
          'Content-Type': mimeType,
          'x-upsert': 'false',
        },
        body: noiDung,
      },
    );
    if (!response.ok) {
      throw new LoiKhoLuuTru(502, 'Không thể lưu ảnh vào kho tài liệu.');
    }
    return path;
  }

  async taoUrlKy(path) {
    const response = await this._goi(
      `/object/sign/${encodeURIComponent(this.bucket)}/${path}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ expiresIn: 300 }),
      },
    );
    if (!response.ok) {
      throw new LoiKhoLuuTru(502, 'Không thể tạo liên kết xem tài liệu.');
    }
    const body = await response.json().catch(() => null);
    if (typeof body?.signedURL !== 'string') {
      throw new LoiKhoLuuTru(502, 'Kho tài liệu trả về liên kết không hợp lệ.');
    }
    const signedPath = body.signedURL.startsWith('/')
      ? body.signedURL
      : `/${body.signedURL}`;
    return `${this.url}/storage/v1${signedPath}`;
  }

  async xoa(path) {
    if (!path) return;
    const response = await this._goi(
      `/object/${encodeURIComponent(this.bucket)}`,
      {
        method: 'DELETE',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ prefixes: [path] }),
      },
    );
    if (!response.ok) {
      throw new LoiKhoLuuTru(502, 'Không thể xóa ảnh khỏi kho tài liệu.');
    }
  }
}

const khoLuuTruTaiXe = new KhoLuuTruTaiXe();
const khoLuuTruBaoMau = new KhoLuuTruTaiXe({
  bucket: process.env.SUPABASE_BAO_MAU_BUCKET || 'ho-so-bao-mau',
  pathPrefix: 'bao-mau',
  tenHoSo: 'bảo mẫu',
});

module.exports = {
  KhoLuuTruTaiXe,
  LoiKhoLuuTru,
  khoLuuTruBaoMau,
  khoLuuTruTaiXe,
};

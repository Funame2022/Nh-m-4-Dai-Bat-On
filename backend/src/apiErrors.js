const MA_LOI_THEO_TRANG_THAI = {
  400: 'DU_LIEU_KHONG_HOP_LE',
  401: 'PHIEN_KHONG_HOP_LE',
  403: 'KHONG_CO_QUYEN',
  404: 'KHONG_TIM_THAY',
  409: 'XUNG_DOT_DU_LIEU',
  429: 'QUA_NHIEU_YEU_CAU',
};

function guiLoi(res, trangThai, maLoi, loi) {
  return res.status(trangThai).json({ maLoi, loi });
}

function ganMaLoiChoPhanHoi(req, res, next) {
  const jsonGoc = res.json;
  res.json = function (noiDung) {
    if (
      this.statusCode >= 400 &&
      noiDung &&
      typeof noiDung === 'object' &&
      !Array.isArray(noiDung)
    ) {
      const loi = noiDung.loi ?? noiDung.canhBao ?? 'Không thể xử lý yêu cầu.';
      return jsonGoc.call(this, {
        ...noiDung,
        maLoi: noiDung.maLoi || MA_LOI_THEO_TRANG_THAI[this.statusCode] || 'LOI_HE_THONG',
        loi,
      });
    }
    return jsonGoc.call(this, noiDung);
  };
  next();
}

function guiLoiTuException(res, error, loiMacDinh = 'Không thể xử lý yêu cầu. Vui lòng thử lại.') {
  if (Number.isInteger(error?.trangThai)) {
    return guiLoi(
      res,
      error.trangThai,
      MA_LOI_THEO_TRANG_THAI[error.trangThai] || 'LOI_NGHIEP_VU',
      error.message,
    );
  }

  console.error('API operation failed:', {
    code: error?.code ?? null,
    name: error?.name ?? 'Error',
    message: error?.message ?? '',
  });
  if (error?.code === '23505') {
    return guiLoi(res, 409, 'XUNG_DOT_DU_LIEU', 'Dữ liệu đã tồn tại hoặc bị trùng.');
  }
  if (error?.code === '23503') {
    return guiLoi(res, 409, 'XUNG_DOT_DU_LIEU', 'Dữ liệu đang được sử dụng và không thể thay đổi.');
  }
  if (error?.code === '23514') {
    return guiLoi(
      res,
      409,
      'XUNG_DOT_DU_LIEU',
      'Không thể thay đổi vì chuyến đã được chốt hoặc dữ liệu không còn hợp lệ.',
    );
  }
  if (error?.code === '22P02') {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Dữ liệu gửi lên không hợp lệ.');
  }

  return guiLoi(res, 500, 'LOI_HE_THONG', loiMacDinh);
}

module.exports = { ganMaLoiChoPhanHoi, guiLoi, guiLoiTuException };

const express = require('express');
const { xacThuc, choPhep } = require('../middleware/auth');
const goongMaps = require('../goongMaps');
const { guiLoiTuException } = require('../apiErrors');

const router = express.Router();
router.use(xacThuc, choPhep('QUAN_LY'));

function laToaDo(giaTri, nhoNhat, lonNhat) {
  if (typeof giaTri !== 'string' || giaTri.trim() === '') return false;
  const so = Number(giaTri);
  return Number.isFinite(so) && so >= nhoNhat && so <= lonNhat;
}

router.get('/goi-y', async (req, res) => {
  const { q, sessionToken, viDo, kinhDo } = req.query;
  if (typeof q !== 'string' || q.trim().length < 3 || q.trim().length > 200) {
    return res.status(400).json({ loi: 'Vui lòng nhập từ 3 đến 200 ký tự để tìm địa điểm.' });
  }
  const coViDo = viDo !== undefined && viDo !== '';
  const coKinhDo = kinhDo !== undefined && kinhDo !== '';
  if (coViDo !== coKinhDo) {
    return res.status(400).json({ loi: 'Cần gửi đủ kinh độ và vĩ độ để gợi ý quanh vị trí.' });
  }
  if (coViDo && (!laToaDo(viDo, -90, 90) || !laToaDo(kinhDo, -180, 180))) {
    return res.status(400).json({ loi: 'Tọa độ gợi ý không hợp lệ.' });
  }
  try {
    const goiY = await goongMaps.timGoiY(q, { sessionToken, viDo, kinhDo });
    return res.json({ goiY });
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.get('/dao-nguoc', async (req, res) => {
  const { viDo, kinhDo } = req.query;
  if (!laToaDo(viDo, -90, 90) || !laToaDo(kinhDo, -180, 180)) {
    return res.status(400).json({ loi: 'Tọa độ không hợp lệ.' });
  }
  try {
    return res.json(await goongMaps.daoNguocToaDo(viDo, kinhDo));
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.get('/:placeId', async (req, res) => {
  const { placeId } = req.params;
  if (!goongMaps.laPlaceIdHopLe(placeId)) {
    return res.status(400).json({ loi: 'Place ID không hợp lệ.' });
  }
  try {
    return res.json(await goongMaps.layChiTietDiaDiem(placeId));
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

module.exports = router;

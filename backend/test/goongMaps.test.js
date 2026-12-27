const { test, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');

const goongMaps = require('../src/goongMaps');

const fetchGoc = global.fetch;
const khoaGoc = process.env.GOONG_API_KEY;
let daGoi = [];

beforeEach(() => {
  daGoi = [];
  process.env.GOONG_API_KEY = 'khoa-thu-nghiem';
});

afterEach(() => {
  global.fetch = fetchGoc;
  if (khoaGoc === undefined) delete process.env.GOONG_API_KEY;
  else process.env.GOONG_API_KEY = khoaGoc;
});

function traJson(data, status = 200) {
  return Promise.resolve(new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json' },
  }));
}

test('timGoiY gọi Goong Autocomplete V2 và chuẩn hóa gợi ý', async () => {
  global.fetch = async (url, options) => {
    daGoi.push({ url, options });
    return traJson({
      predictions: [
        { place_id: 'goong-p1', description: 'Chợ Bến Thành, TP.HCM' },
        { description: 'Không có place id' },
        {
          place_id: 'goong-p2',
          structured_formatting: { main_text: 'Bến Thành', secondary_text: 'Quận 1' },
        },
      ],
      status: 'OK',
    });
  };

  const ketQua = await goongMaps.timGoiY('chợ bến thành', {
    sessionToken: 'phien-1',
    viDo: 10.77,
    kinhDo: 106.7,
  });

  assert.equal(daGoi.length, 1);
  const url = new URL(daGoi[0].url);
  assert.equal(url.origin + url.pathname, 'https://rsapi.goong.io/v2/place/autocomplete');
  assert.equal(daGoi[0].options.method, 'GET');
  assert.equal(url.searchParams.get('api_key'), 'khoa-thu-nghiem');
  assert.equal(url.searchParams.get('input'), 'chợ bến thành');
  assert.equal(url.searchParams.get('location'), '10.77,106.7');
  assert.equal(url.searchParams.get('radius'), '50');
  assert.equal(url.searchParams.get('limit'), '5');
  assert.deepEqual(ketQua, [
    { placeId: 'goong-p1', text: 'Chợ Bến Thành, TP.HCM' },
    { placeId: 'goong-p2', text: 'Bến Thành, Quận 1' },
  ]);
});

test('timGoiY trả danh sách rỗng khi Goong báo ZERO_RESULTS', async () => {
  global.fetch = async () => traJson({ status: 'ZERO_RESULTS' });
  assert.deepEqual(await goongMaps.timGoiY('địa danh không tồn tại'), []);
});

test('timGoiY từ chối từ khóa dưới 3 ký tự trước khi gọi mạng', async () => {
  global.fetch = async () => {
    throw new Error('không được gọi mạng');
  };
  await assert.rejects(
    () => goongMaps.timGoiY('ab'),
    (error) => error.trangThai === 400,
  );
});

test('layChiTietDiaDiem trả địa chỉ và tọa độ từ Goong Place Detail V2', async () => {
  global.fetch = async (url) => {
    daGoi.push({ url });
    return traJson({
      result: {
        place_id: 'goong-detail-1',
        formatted_address: '123 Đường Test, Quận 1, TP.HCM',
        geometry: { location: { lat: 10.781, lng: 106.702 } },
      },
      status: 'OK',
    });
  };

  const ketQua = await goongMaps.layChiTietDiaDiem('goong-detail-1');

  const url = new URL(daGoi[0].url);
  assert.equal(url.pathname, '/v2/place/detail');
  assert.equal(url.searchParams.get('place_id'), 'goong-detail-1');
  assert.deepEqual(ketQua, {
    placeId: 'goong-detail-1',
    diaChi: '123 Đường Test, Quận 1, TP.HCM',
    viDo: 10.781,
    kinhDo: 106.702,
  });
});

test('daoNguocToaDo trả Place ID và địa chỉ từ Goong Geocode V2', async () => {
  global.fetch = async (url) => {
    daGoi.push({ url });
    return traJson({
      results: [{
        place_id: 'goong-reverse-1',
        formatted_address: 'Cổng trường THPT, Quận 10',
        geometry: { location: { lat: 10.772, lng: 106.698 } },
      }],
      status: 'OK',
    });
  };

  const ketQua = await goongMaps.daoNguocToaDo(10.772, 106.698);

  const url = new URL(daGoi[0].url);
  assert.equal(url.pathname, '/v2/geocode');
  assert.equal(url.searchParams.get('latlng'), '10.772,106.698');
  assert.equal(ketQua.placeId, 'goong-reverse-1');
  assert.equal(ketQua.diaChi, 'Cổng trường THPT, Quận 10');
  assert.equal(ketQua.viDo, 10.772);
  assert.equal(ketQua.kinhDo, 106.698);
});

test('daoNguocToaDo vẫn trả địa chỉ tạm khi Goong thiếu Place ID', async () => {
  global.fetch = async () => traJson({
    results: [{
      formatted_address: '10 Đường Chưa Có Place ID, Quận 1',
    }],
    status: 'OK',
  });

  const ketQua = await goongMaps.daoNguocToaDo(10.771, 106.691);

  assert.equal(ketQua.placeId, '');
  assert.equal(ketQua.diaChi, '10 Đường Chưa Có Place ID, Quận 1');
  assert.equal(ketQua.viDo, 10.771);
  assert.equal(ketQua.kinhDo, 106.691);
});

test('daoNguocToaDo trả lỗi nghiệp vụ khi không có kết quả', async () => {
  global.fetch = async () => traJson({ results: [], status: 'OK' });

  await assert.rejects(
    () => goongMaps.daoNguocToaDo(10.772, 106.698),
    (error) => error.trangThai === 404 && /Không tìm thấy địa chỉ/.test(error.message),
  );
});

test('báo 503 rõ cấu hình khi thiếu GOONG_API_KEY', async () => {
  delete process.env.GOONG_API_KEY;
  global.fetch = async () => {
    throw new Error('không được gọi mạng');
  };

  await assert.rejects(
    () => goongMaps.timGoiY('bến thành'),
    (error) => error.trangThai === 503 && /chưa được cấu hình/.test(error.message),
  );
});

test('chuyển lỗi upstream thành 503 không lộ nội dung upstream', async () => {
  global.fetch = async () => traJson({ error_message: 'secret upstream detail' }, 500);

  await assert.rejects(
    () => goongMaps.layChiTietDiaDiem('goong-detail-1'),
    (error) => error.trangThai === 503 && !error.message.includes('secret upstream detail'),
  );
});

test('layChiDuong tao tung chang theo dung thu tu diem dung', async () => {
  global.fetch = async (url) => {
    daGoi.push({ url });
    const index = daGoi.length;
    return traJson({
      routes: [{
        overview_polyline: { points: `encoded-${index}` },
        legs: [{
          distance: { value: index * 100 },
          duration: { value: index * 30 },
        }],
      }],
    });
  };

  const ketQua = await goongMaps.layChiDuong(
    { viDo: 10.77, kinhDo: 106.7 },
    [
      { viDo: 10.78, kinhDo: 106.71 },
      { viDo: 10.79, kinhDo: 106.72 },
    ],
  );

  assert.equal(daGoi.length, 2);
  const changDau = new URL(daGoi[0].url);
  const changCuoi = new URL(daGoi[1].url);
  assert.equal(changDau.pathname, '/Direction');
  assert.equal(changDau.searchParams.get('origin'), '10.77,106.7');
  assert.equal(changDau.searchParams.get('destination'), '10.78,106.71');
  assert.equal(changCuoi.searchParams.get('origin'), '10.78,106.71');
  assert.equal(changCuoi.searchParams.get('destination'), '10.79,106.72');
  assert.equal(changDau.searchParams.get('vehicle'), 'car');
  assert.equal(changDau.searchParams.get('api_key'), 'khoa-thu-nghiem');
  assert.deepEqual(ketQua, {
    segments: ['encoded-1', 'encoded-2'],
    legs: [
      { distanceMeters: 100, durationSeconds: 30 },
      { distanceMeters: 200, durationSeconds: 60 },
    ],
    distanceMeters: 300,
    durationSeconds: 90,
  });
});

test('layChiDuong khong goi mang neu toa do diem dung khong hop le', async () => {
  global.fetch = async () => {
    throw new Error('khong duoc goi mang');
  };

  await assert.rejects(
    () => goongMaps.layChiDuong(
      { viDo: 10.77, kinhDo: 106.7 },
      [{ viDo: 91, kinhDo: 106.7 }],
    ),
    (error) => error.trangThai === 400,
  );
});

test('layChiDuongChiTiet doc cac buoc chi duong va loai bo HTML', async () => {
  global.fetch = async (url) => {
    daGoi.push({ url });
    const index = daGoi.length;
    return traJson({
      routes: [{
        overview_polyline: { points: `encoded-${index}` },
        legs: [{
          distance: { value: 400 },
          duration: { value: 90 },
          steps: [{
            html_instructions: 'Rẽ <b>phải</b> vào đường A',
            maneuver: 'turn-right',
            distance: { value: 120 },
            duration: { value: 20 },
            start_location: { lat: 10.77, lng: 106.7 },
            end_location: { lat: 10.78, lng: 106.71 },
            polyline: { points: `step-${index}` },
          }],
        }],
      }],
    });
  };

  const ketQua = await goongMaps.layChiDuongChiTiet(
    { viDo: 10.77, kinhDo: 106.7 },
    [{ viDo: 10.78, kinhDo: 106.71 }],
  );

  assert.equal(ketQua.segments.length, 1);
  assert.equal(ketQua.steps.length, 1);
  assert.equal(ketQua.steps[0].huongDan, 'Rẽ phải vào đường A');
  assert.equal(ketQua.steps[0].chiDan, 'turn-right');
  assert.equal(ketQua.steps[0].legIndex, 0);
  assert.equal(ketQua.steps[0].khoangCachM, 120);
  assert.equal(ketQua.steps[0].viDo, 10.77);
  assert.equal(ketQua.legs[0].steps.length, 1);
});
